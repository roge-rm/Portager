#!/usr/bin/env python3
"""Reads the bot match reports in a folder, named MAP-MODE-seedN.json, and
prints one Markdown table with a row per map and mode.

    python3 tools/bot_match/summary.py DIR

Captures, grabs and returns are summed over the seeds. Stuck is each match's
total stuck time over all its bots, the figure --check limits to 60 s: the
table shows the worst match and its seed, and the mean. First capture is the
mean over the seeds that scored, with how many did.
"""
import json
import re
import sys
from pathlib import Path

NAME = re.compile(r"^(?P<map>.+)-(?P<mode>ctf|haul)-seed(?P<seed>\d+)\.json$")


def main() -> int:
    folder = Path(sys.argv[1])
    rows: dict[tuple[str, str], list[dict]] = {}
    for path in sorted(folder.glob("*.json")):
        m = NAME.match(path.name)
        if not m:
            continue
        report = json.loads(path.read_text())
        report["_seed"] = int(m["seed"])
        rows.setdefault((m["map"], m["mode"]), []).append(report)
    if not rows:
        print(f"No reports in {folder}", file=sys.stderr)
        return 1
    minutes = {r["simulated_seconds"] / 60.0 for rs in rows.values() for r in rs}
    bots = {r["bots_per_team"] for rs in rows.values() for r in rs}
    print(f"Bot match summary: {', '.join(f'{b}' for b in sorted(bots))} bots a team, "
          f"{', '.join(f'{m:g}' for m in sorted(minutes))} minutes a match.\n")
    print("| Map | Mode | Seeds | Scores | Scores a match | Grabs | Returns | Worst stuck s (seed) | Mean stuck s | Seeds over 60 s | First score s (seeds) | First grab s |")
    print("|---|---|---|---|---|---|---|---|---|---|---|---|")
    for (map_name, mode), reports in sorted(rows.items()):
        reports.sort(key=lambda r: r["_seed"])
        n = len(reports)
        scores = sum(r["totals"]["captures"] for r in reports)
        grabs = sum(r["totals"]["grabs"] for r in reports)
        returns = sum(r["totals"]["returns"] for r in reports)
        stuck = [(r["totals"]["time_stuck"], r["_seed"]) for r in reports]
        worst = max(stuck)
        mean_stuck = sum(s for s, _ in stuck) / n
        over = sum(1 for s, _ in stuck if s >= 60.0)
        firsts = []
        grabs_at = []
        for r in reports:
            caps = [e["seconds"] for e in r["flag_events"] if e["event"] == "captured"]
            if caps:
                firsts.append(min(caps))
            if r.get("first_grab_seconds") is not None:
                grabs_at.append(r["first_grab_seconds"])
        first = f"{sum(firsts) / len(firsts):.0f} ({len(firsts)}/{n})" if firsts else f"none (0/{n})"
        grab = f"{sum(grabs_at) / len(grabs_at):.0f}" if grabs_at else "none"
        print(f"| {map_name} | {mode} | {n} | {scores} | {scores / n:.2f} | {grabs} | {returns} | "
              f"{worst[0]:.1f} ({worst[1]}) | {mean_stuck:.1f} | {over} | {first} | {grab} |")
    return 0


if __name__ == "__main__":
    sys.exit(main())
