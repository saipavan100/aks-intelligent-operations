"""Ask the Foundry agent why a namespace is failing, and check the evidence it cites."""
import argparse
import json
import os

from azure.ai.projects import AIProjectClient
from azure.identity import DefaultAzureCredential
from jsonschema import ValidationError, validate

from cluster import Cluster
from create_agent import AGENT_NAME, REPORT_TOOL, VERDICT

# Bounds the cost of a run if the model keeps asking for more evidence.
MAX_ROUNDS = 8


def diagnose(openai, cluster, seen, tokens):
    """Return the agent's diagnosis. Tool results and token use are added to seen and tokens as they happen."""
    conversation = openai.conversations.create()
    message = f"Diagnose the namespace {cluster.namespace}."
    try:
        for _ in range(MAX_ROUNDS):
            response = openai.responses.create(conversation=conversation.id, input=message)
            tokens["input"] += response.usage.input_tokens
            tokens["output"] += response.usage.output_tokens
            calls = [item for item in response.output if item.type == "function_call"]
            if not calls:
                message = f"Use the tools to read the cluster, then call {REPORT_TOOL}."
                continue
            # A report sent together with the first reads was written before their results arrived.
            has_read = bool(seen)
            message = []
            for call in calls:
                try:
                    arguments = json.loads(call.arguments)
                except json.JSONDecodeError as error:
                    output = f"error: the arguments are not valid JSON: {error}"
                else:
                    if call.name == REPORT_TOOL:
                        fault = _fault(arguments, seen) if has_read else "read the cluster first, with list_pods"
                        if not fault:
                            return arguments
                        print(f"Sent back:   {fault}")
                        output = f"error: {fault}"
                    else:
                        output = cluster.call(call.name, arguments)
                        seen.append({"tool": call.name, "arguments": call.arguments, "output": output})
                message.append({"type": "function_call_output", "call_id": call.call_id, "output": output})
        raise RuntimeError(f"No diagnosis after {MAX_ROUNDS} rounds")
    finally:
        openai.conversations.delete(conversation_id=conversation.id)


def _flat(text):
    # Quotes from JSON results may differ from the raw text only in escaping and spacing.
    return " ".join(text.replace("\\", "").split())


def is_supported(evidence, seen):
    """True if the quote really appears in a result of the tool it is attributed to."""
    quote = _flat(evidence["quote"])
    return bool(quote) and any(
        quote in _flat(result["output"]) for result in seen if result["tool"] == evidence["tool"]
    )


def _fault(report, seen):
    """Say what is wrong with a report, or return None. The model can send one that breaks the schema."""
    try:
        validate(report, VERDICT)
    except ValidationError as error:
        return f"{error.json_path}: {error.message}"
    if report["verdict"] in ("image_pull_failure", "application_crash") and not report["evidence"]:
        return "a failure needs at least one evidence quote"
    for item in report["evidence"]:
        if not is_supported(item, seen):
            return f"this quote is not in any {item['tool']} result, copy one line exactly: {item['quote']}"
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--namespace", default="desk")
    parser.add_argument("--expect", help="fail unless this is the verdict")
    parser.add_argument("--save", help="write the diagnosis and every tool result to this JSON file")
    args = parser.parse_args()

    diagnosis, seen, tokens = None, [], {"input": 0, "output": 0}
    try:
        with (
            AIProjectClient(
                endpoint=os.environ["FOUNDRY_PROJECT_ENDPOINT"], credential=DefaultAzureCredential()
            ) as project,
            project.get_openai_client(agent_name=AGENT_NAME) as openai,
        ):
            diagnosis = diagnose(openai, Cluster(args.namespace), seen, tokens)
    finally:
        # Keep the evidence of a failed run too.
        if args.save:
            with open(args.save, "w", encoding="utf-8") as file:
                json.dump({"diagnosis": diagnosis, "tool_results": seen, "tokens": tokens}, file, indent=2)

    print(f"Verdict:     {diagnosis['verdict']}")
    print(f"Pod:         {diagnosis['pod'] or '-'}")
    print(f"Explanation: {diagnosis['explanation']}")
    print("Evidence, every quote found in the cluster output:")
    for item in diagnosis["evidence"]:
        print(f"  [{item['tool']}] {item['quote']}")
    print(f"Next step:   {diagnosis['next_step']}")
    print(f"Tools run:   {', '.join(result['tool'] for result in seen)}")
    print(f"Tokens:      {tokens['input']} in, {tokens['output']} out")

    if args.expect:
        if diagnosis["verdict"] != args.expect:
            parser.exit(1, f"FAILED: expected {args.expect}\n")
        print("PASSED: the verdict is correct")


if __name__ == "__main__":
    main()
