"""Read-only view of one Kubernetes namespace, used as the agent's tools."""
import json
import subprocess

ACCOUNT = "diagnosis-agent"
LOG_LINES = 60


def _tool(name, description, properties):
    return {
        "name": name,
        "description": description,
        "parameters": {
            "type": "object",
            "properties": properties,
            "required": list(properties),
            "additionalProperties": False,
        },
    }


_POD = {"pod": {"type": "string", "description": "Exact pod name from list_pods."}}
TOOLS = [
    _tool("list_pods", "List every pod with its phase and container states.", {}),
    _tool("get_events", "Get the Kubernetes events recorded for one pod.", _POD),
    _tool(
        "get_logs",
        f"Get the last {LOG_LINES} log lines of one pod.",
        {
            **_POD,
            "previous": {
                "type": "boolean",
                "description": "True reads the container run before the latest restart.",
            },
        },
    ),
]


class Cluster:
    """Runs kubectl as the agent's service account, so the cluster enforces read-only access."""

    def __init__(self, namespace):
        self.namespace = namespace

    def _kubectl(self, *args):
        result = subprocess.run(
            [
                "kubectl",
                f"--namespace={self.namespace}",
                f"--as=system:serviceaccount:{self.namespace}:{ACCOUNT}",
                "--request-timeout=20s",
                *args,
            ],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        if result.returncode:
            raise RuntimeError(result.stderr.strip())
        return result.stdout

    def call(self, name, arguments):
        """Run one tool the model asked for. Errors go back to the model as text."""
        if name not in {tool["name"] for tool in TOOLS}:
            return f"error: unknown tool {name}"
        try:
            return getattr(self, name)(**arguments)
        except (RuntimeError, TypeError) as error:
            return f"error: {error}"

    def list_pods(self):
        pods = json.loads(self._kubectl("get", "pods", "-o", "json"))["items"]
        return json.dumps([_summary(pod) for pod in pods], indent=1)

    def get_events(self, pod):
        events = json.loads(
            self._kubectl("get", "events", f"--field-selector=involvedObject.name={pod}", "-o", "json")
        )["items"]
        return json.dumps(
            [
                {
                    "type": event.get("type"),
                    "reason": event.get("reason"),
                    "count": event.get("count"),
                    "message": event.get("message"),
                }
                for event in events
            ],
            indent=1,
        )

    def get_logs(self, pod, previous):
        # The -- stops a pod name that starts with a dash from being read as an option.
        logs = self._kubectl("logs", f"--tail={LOG_LINES}", f"--previous={str(previous).lower()}", "--", pod)
        return logs or "(no log lines)"


def _summary(pod):
    """Keep only what a diagnosis needs. Environment values are left out on purpose."""
    return {
        "pod": pod["metadata"]["name"],
        "phase": pod["status"].get("phase"),
        "containers": [
            {
                "name": status["name"],
                "image": status["image"],
                "ready": status["ready"],
                "restarts": status["restartCount"],
                "state": status.get("state"),
                "last_state": status.get("lastState"),
            }
            for status in pod["status"].get("containerStatuses", [])
        ],
    }
