"""Break the incident desk backend in a known way, or repair it. This uses your own access, not the agent's."""
import argparse
import json
import subprocess

SAVED_IMAGE = "diagnosis-lab/original-image"


def kubectl(namespace, *args):
    return subprocess.run(
        ["kubectl", "-n", namespace, *args], check=True, capture_output=True, text=True
    ).stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["image-pull", "crash", "reset"])
    parser.add_argument("--namespace", default="desk")
    args = parser.parse_args()

    def run(*command):
        return kubectl(args.namespace, *command)

    deployment = json.loads(run("get", "deployment/backend", "-o", "json"))
    saved = deployment["metadata"].get("annotations", {}).get(SAVED_IMAGE)

    if args.action == "reset":
        if not saved:
            parser.exit(message="Nothing to reset.\n")
        run("set", "image", "deployment/backend", f"backend={saved}")
        run("set", "env", "deployment/backend", "DB_PATH-")
        run("rollout", "status", "deployment/backend", "--timeout=180s")
        run("annotate", "deployment/backend", f"{SAVED_IMAGE}-")
        print("Backend repaired.")
        return

    if saved:
        parser.error("a failure is already active, run reset first")
    image = deployment["spec"]["template"]["spec"]["containers"][0]["image"]
    run("annotate", "deployment/backend", f"{SAVED_IMAGE}={image}")
    if args.action == "image-pull":
        # The .invalid domain never resolves, so this image can never be downloaded.
        run("set", "image", "deployment/backend", "backend=example.invalid/backend:missing")
    else:
        # The folder does not exist, so SQLite cannot open its file and the API exits on start.
        run("set", "env", "deployment/backend", "DB_PATH=/missing/board.db")
    print(f"Triggered {args.action}. Give it about a minute, then run diagnose.py.")


if __name__ == "__main__":
    main()
