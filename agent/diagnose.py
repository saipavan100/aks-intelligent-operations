"""Ask the Foundry agent why a namespace is failing, and check the evidence it cites."""
import argparse
import json
import os

from azure.ai.projects import AIProjectClient
from azure.identity import DefaultAzureCredential

from cluster import Cluster
from create_agent import AGENT_NAME

# Bounds the cost of a run if the model keeps asking for more evidence.
MAX_ROUNDS = 8


def diagnose(openai, cluster):
    """Return the agent's diagnosis, the tool results it saw and the tokens it used."""
    seen, tokens = [], {"input": 0, "output": 0}
    conversation = openai.conversations.create()
    message = f"Diagnose the namespace {cluster.namespace}."
    try:
        for _ in range(MAX_ROUNDS):
            response = openai.responses.create(conversation=conversation.id, input=message)
            tokens["input"] += response.usage.input_tokens
            tokens["output"] += response.usage.output_tokens
            calls = [item for item in response.output if item.type == "function_call"]
            if not calls:
                return json.loads(response.output_text), seen, tokens
            message = []
            for call in calls:
                output = cluster.call(call.name, json.loads(call.arguments))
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--namespace", default="desk")
    parser.add_argument("--save", help="write the diagnosis and every tool result to this JSON file")
    args = parser.parse_args()

    with (
        AIProjectClient(
            endpoint=os.environ["FOUNDRY_PROJECT_ENDPOINT"], credential=DefaultAzureCredential()
        ) as project,
        project.get_openai_client(agent_name=AGENT_NAME) as openai,
    ):
        diagnosis, seen, tokens = diagnose(openai, Cluster(args.namespace))

    print(f"Verdict:     {diagnosis['verdict']}")
    print(f"Pod:         {diagnosis['pod'] or '-'}")
    print(f"Explanation: {diagnosis['explanation']}")
    print("Evidence:")
    for item in diagnosis["evidence"]:
        mark = "found in cluster output" if is_supported(item, seen) else "NOT FOUND, do not trust"
        print(f"  [{item['tool']}] {item['quote']}  ({mark})")
    print(f"Next step:   {diagnosis['next_step']}")
    print(f"Tokens:      {tokens['input']} in, {tokens['output']} out")

    if args.save:
        with open(args.save, "w", encoding="utf-8") as file:
            json.dump({"diagnosis": diagnosis, "tool_results": seen, "tokens": tokens}, file, indent=2)


if __name__ == "__main__":
    main()
