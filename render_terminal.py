"""Play or watch the current Gugu Penguin game through its web API."""

import argparse
import json
import re
import time
from urllib.request import Request, urlopen

RENDER_URL = "https://penguinfight.onrender.com"
DIRECTIONS = {"n", "s", "e", "w", "up", "down"}
ITEM_COMMANDS = {"take", "drop", "craft", "use"}
TURN_COMMANDS = {"deliver", "hide", "rest"}
REQUEST_ERRORS = (OSError, ValueError, KeyError, TypeError)


def read_state(origin, action=None):
    path = "/api/state" if action is None else "/api/action"
    request = Request(origin + path, headers={"Cache-Control": "no-cache"})
    if action is not None:
        request.add_header("Content-Type", "application/json")
        request.data = json.dumps(action).encode("utf-8")
    with urlopen(request, timeout=35) as response:
        state = json.load(response)
    if not isinstance(state, dict) or not {"turn", "mouse_at"}.issubset(state):
        raise ValueError("The address did not return a Gugu Penguin game state.")
    return state


def show_state(state):
    print(
        f"Turn {state['turn']} | {state['room_title']} ({state['mouse_at']})"
        f" | Homeowner in {state['turns_left']} turns"
        f" | Stamina {state['stamina']}/{state['max_stamina']}"
        f" | Carry {state['carry_weight']}/{state['max_weight']}g"
        f" | Alert {state['alert']}%",
        flush=True,
    )
    print(f"  {state['player_msg']}")
    for event in state["events"]:
        print(f"  {event}")
    if state["status_msg"]:
        print(f"  {state['status_msg']}", flush=True)


def show_room(state):
    items = [item["id"] for item in state["items"] if item["room"] == state["mouse_at"]]
    exits = [f"{exit_['dir']} -> {exit_['to']}" for exit_ in state["exits"]]
    print(f"  Items here: {', '.join(items) or '(none)'}")
    print(f"  Exits: {', '.join(exits) or '(none)'}")


def show_inventory(state):
    items = [f"{item['id']} ({item['weight']}g)" for item in state["inventory"]]
    print(f"  Pouch: {', '.join(items) or '(empty)'}")
    print(f"  Delivered: {', '.join(state['delivered']) or '(none)'}")


def watch(origin):
    print("Watching the online game. Press Ctrl+C to return to the command prompt.", flush=True)
    previous = None
    try:
        while True:
            try:
                state = read_state(origin)
                if state != previous:
                    print()
                    show_state(state)
                    previous = state
            except REQUEST_ERRORS as error:
                print(f"Waiting for the online game ({error}).", flush=True)
            time.sleep(2)
    except KeyboardInterrupt:
        print()


def parse_action(command):
    if command in DIRECTIONS:
        return {"cmd": "move", "arg": command}
    if command in TURN_COMMANDS or command == "wait":
        return {"cmd": "rest" if command == "wait" else command}
    match = re.fullmatch(r"([a-z]+)\(\s*([a-z][a-z0-9_]*)\s*\)", command)
    if match and match[1] in ITEM_COMMANDS:
        return {"cmd": match[1], "arg": match[2]}
    return None


def show_help():
    print("look.  inv.  watch.  help.  quit.")
    print("n.  s.  e.  w.  up.  down.  rest.  hide.  deliver.")
    print("take(Item).  drop(Item).  craft(Gadget).  use(Gadget).")


def play(origin):
    show_help()
    while True:
        try:
            command = input("render> ").strip().lower().removesuffix(".")
        except (EOFError, KeyboardInterrupt):
            print()
            return
        if not command:
            continue
        if command in {"quit", "halt"}:
            return
        if command == "help":
            show_help()
            continue
        if command == "watch":
            watch(origin)
            continue
        action = parse_action(command)
        if command not in {"look", "inv", "inventory"} and action is None:
            print("Unknown game command. Enter help. to see the commands.")
            continue
        try:
            state = read_state(origin, action)
            show_state(state)
            if command == "look":
                show_room(state)
            if command in {"inv", "inventory"}:
                show_inventory(state)
        except REQUEST_ERRORS as error:
            print(f"Could not read the online game ({error}).")
            if action is not None:
                print("Enter look. to check the current turn before repeating the command.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", default=RENDER_URL, help="Game server URL")
    parser.add_argument("--watch", action="store_true", help="Watch for changes before opening the prompt")
    args = parser.parse_args()
    origin = args.url.rstrip("/")
    print(f"Gugu Penguin online game: {origin}/", flush=True)
    if args.watch:
        watch(origin)
    else:
        try:
            show_state(read_state(origin))
        except REQUEST_ERRORS as error:
            print(f"Could not read the online game ({error}). Try look. to reconnect.")
    play(origin)


if __name__ == "__main__":
    main()
