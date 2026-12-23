"""Print everything the agent could read in a namespace, without calling a model."""
import argparse
import json

from cluster import Cluster


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--namespace", default="desk")
    cluster = Cluster(parser.parse_args().namespace)

    pods = cluster.list_pods()
    print(pods)
    for pod in json.loads(pods):
        name = pod["pod"]
        print(f"--- {name} events\n{cluster.call('get_events', {'pod': name})}")
        for previous in (False, True):
            logs = cluster.call("get_logs", {"pod": name, "previous": previous})
            print(f"--- {name} logs, previous={previous}\n{logs}")


if __name__ == "__main__":
    main()
