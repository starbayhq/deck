"""When does the next ferry leave the harbor?"""

from datetime import datetime, time

FERRIES = [
    time(8, 10),
    time(9, 40),
    time(11, 20),
    time(14, 0),
    time(16, 45),
]


def next_ferry(now: time) -> time | None:
    """The first one that hasn't left yet."""
    for ferry in FERRIES:
        if ferry > now:
            return ferry
    return None


if __name__ == "__main__":
    ferry = next_ferry(datetime.now().time())
    if ferry:
        print(f"The next ferry leaves at {ferry:%H:%M}.")
    else:
        print("The last ferry has left.")
