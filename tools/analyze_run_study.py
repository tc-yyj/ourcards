"""Inspect a completed run study; observations are not human player win rates."""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
from statistics import mean, median


SOYO = "0203101"


def avg(values):
    values = list(values)
    return round(mean(values), 3) if values else None


def group_battles(battles):
    injured = [b for b in battles if b["entry_hp"] < b["max_hp"]]
    deeply_injured = [b for b in battles if b["entry_hp"] <= b["max_hp"] * 0.5]
    return {
        "count": len(battles),
        "losses": sum(b["result"] == "lose" for b in battles),
        "rounds_mean": avg(b["rounds"] for b in battles),
        "rounds_median": median([b["rounds"] for b in battles]) if battles else None,
        "rounds_max": max((b["rounds"] for b in battles), default=None),
        "rounds_distribution": dict(sorted(Counter(b["rounds"] for b in battles).items())),
        "entry_hp_mean": avg(b["entry_hp"] for b in battles),
        "exit_hp_mean": avg(b["exit_hp"] for b in battles),
        "net_loss_mean": avg(b["net_hp_loss"] for b in battles),
        "raw_damage_mean": avg(b["stats"]["damage_taken"] for b in battles),
        "effective_heal_mean": avg(b["stats"]["healing"] for b in battles),
        "net_recovery_fights": sum(b["net_hp_loss"] < 0 for b in battles),
        "zero_hp_damage_fights": sum(b["stats"]["damage_taken"] == 0 for b in battles),
        "injured_entries": len(injured),
        "full_healed_from_injured": sum(b["exit_hp"] == b["max_hp"] for b in injured),
        "half_hp_entries": len(deeply_injured),
        "full_healed_from_half_hp": sum(b["exit_hp"] == b["max_hp"] for b in deeply_injured),
        "record_entry_mean": avg(len(b.get("records_at_entry", [])) for b in battles),
        "record_used_mean": avg(b["stats"]["records"] for b in battles),
        "bonds_mean": avg(b["stats"]["bonds"] for b in battles),
        "wasted_energy_per_round": avg(b["wasted_energy"] / max(1, b["rounds"]) for b in battles),
        "pressure_fights": sum(b["pressure_turns"] > 0 for b in battles),
        "phase_two_fights": sum(b["phase_two_turns"] > 0 for b in battles),
        "phase_two_rounds_mean": avg(b["phase_two_turns"] for b in battles),
    }


def run_group(runs):
    died = [r for r in runs if r["outcome"] == "defeat"]
    return {
        "count": len(runs),
        "wins": sum(r["outcome"] == "victory" for r in runs),
        "deaths_by_act": dict(Counter(r["battles"][-1]["stage"] for r in died)),
        "deaths_by_progress_and_kind": dict(Counter(f"n{r['battles'][-1]['progress']}:{r['battles'][-1]['kind']}" for r in died)),
        "losses_before_soyo_joined": sum(SOYO in r["planned_party"] and SOYO not in r["battles"][-1]["party"] for r in died),
        "losses_after_soyo_joined": sum(SOYO in r["battles"][-1]["party"] for r in died),
        "mean_positive_map_healing": avg(sum(max(0, s["hp_gain"]) for s in r["support"]) for r in runs),
        "mean_map_hp_cost": avg(sum(max(0, -s["hp_gain"]) for s in r["support"]) for r in runs),
        "mean_loot_healing": avg(sum(b.get("loot_healing", 0) for b in r["battles"]) for r in runs),
        "mean_combat_healing": avg(sum(b["stats"]["healing"] for b in r["battles"]) for r in runs),
        "mean_final_deck_size": avg(len(r["final_deck"]) for r in runs),
    }


def profile_report(runs, cards, roles, enemy_defs):
    battles = [b for r in runs for b in r["battles"]]
    result = run_group(runs)
    result["soyo_planned_join_act"] = {}
    for join in range(4):
        selected = [r for r in runs if (r["planned_party"].index(SOYO) + 1 if SOYO in r["planned_party"] else 0) == join]
        result["soyo_planned_join_act"]["never" if join == 0 else str(join)] = run_group(selected)
    result["starter"] = {roles.get(role, role): run_group([r for r in runs if r["starter"] == role]) for role in roles}
    result["planned_team"] = {}
    for team in sorted({tuple(sorted(r["planned_party"])) for r in runs}):
        selected = [r for r in runs if tuple(sorted(r["planned_party"])) == team]
        result["planned_team"][" / ".join(roles.get(role, role) for role in team)] = run_group(selected)
    result["by_actual_soyo_and_encounter"] = {}
    result["normal_enemy_count"] = {}
    result["by_act"] = {}
    for has_soyo in (False, True):
        for kind in ("battle", "elite", "boss", "event"):
            selected = [b for b in battles if (SOYO in b["party"]) == has_soyo and b["kind"] == kind]
            result["by_actual_soyo_and_encounter"][f"soyo_{has_soyo}:{kind}"] = group_battles(selected)
    for count in (1, 2, 3):
        selected = [b for b in battles if b["kind"] == "battle" and len(b["enemies"]) == count]
        result["normal_enemy_count"][str(count)] = group_battles(selected)
    for act in (1, 2, 3):
        result["by_act"][str(act)] = {kind: group_battles([b for b in battles if b["stage"] == act and b["kind"] == kind]) for kind in ("battle", "elite", "boss", "event")}
    result["event_elites"] = group_battles([b for b in battles if b["kind"] == "event" and any(enemy_defs[e["id"]].get("kind", enemy_defs[e["id"]].get("tier")) == "elite" for e in b["enemies"])])
    result["first_boss_by_starter"] = {
        roles.get(role, role): group_battles([b for r in runs if r["starter"] == role for b in r["battles"] if b["kind"] == "boss" and b["stage"] == 1])
        for role in roles
    }
    offered, chosen, played, seen, owned = (Counter() for _ in range(5))
    for run in runs:
        for reward in run["rewards"]:
            offered.update(reward["candidates"])
            if reward["chosen"]: chosen[reward["chosen"]] += 1
        owned.update(str(c["id"]) for c in run["final_deck"])
        for battle in run["battles"]:
            played.update(battle["played_cards"])
            seen.update(battle["seen_cards"])
    result["cards"] = {
        ident: {
            "name": cards.get(ident, {}).get("name", ident),
            "cost": cards.get(ident, {}).get("cost"),
            "offered": offered[ident], "chosen": chosen[ident],
            "take_percent": round(100 * chosen[ident] / offered[ident], 2) if offered[ident] else None,
            "plays": played[ident], "unique_cards_seen_in_battles": seen[ident], "final_deck_copies": owned[ident],
            "operations": cards.get(ident, {}).get("operations", []),
        }
        for ident in sorted(set(offered) | set(played) | set(seen) | set(owned))
    }
    record_uses = Counter(log["id"] for b in battles for log in b["record_use_log"])
    result["records_used"] = dict(record_uses)
    result["diagnostics"] = {
        "stuck_runs": sum(r["outcome"] not in ("victory", "defeat") for r in runs),
        "action_limit_hits": sum(b["action_limit_hits"] for b in battles),
        "max_actions_per_turn": max((b["max_turn_actions"] for b in battles), default=None),
        "max_rounds": max((b["rounds"] for b in battles), default=None),
    }
    return result


def healing_report(raw, paired_reference):
    paired = {(r["seed"], r["profile"]): r for r in paired_reference["reports"]}
    differences = []
    for run in raw["reports"]:
        baseline = paired.get((run["seed"], run["profile"]))
        if baseline is None:
            differences.append({"seed": run["seed"], "profile": run["profile"], "reason": "missing reference"})
            continue
        comparable = ["outcome", "hp", "max_hp", "final_deck", "final_records", "rewards", "nodes"]
        changed = [key for key in comparable if run[key] != baseline[key]]
        if len(run["battles"]) != len(baseline["battles"]): changed.append("battle_count")
        else:
            for i, (a, b) in enumerate(zip(run["battles"], baseline["battles"])):
                if {k: v for k, v in a.items() if k not in ("healing_sources", "healing_attempts")} != b:
                    changed.append(f"battle_{i}")
        if changed: differences.append({"seed": run["seed"], "profile": run["profile"], "changed": changed})
    result = {"source_unchanged": raw["source_hashes"] == raw["source_hashes_after"], "runs": len(raw["reports"]), "instrumentation_differences": differences, "profiles": {}}
    for profile in sorted({r["profile"] for r in raw["reports"]}):
        battles = [b for r in raw["reports"] if r["profile"] == profile for b in r["battles"] if SOYO in b["party"]]
        groups = {}
        for kind in ("all", "battle", "elite", "boss", "event"):
            selected = [b for b in battles if kind == "all" or b["kind"] == kind]
            sources, attempts = Counter(), Counter()
            for b in selected:
                sources.update(b.get("healing_sources", {}))
                attempts.update(b.get("healing_attempts", {}))
            total = sum(b["stats"]["healing"] for b in selected)
            groups[kind] = {**group_battles(selected), "total_effective_healing": total, "sources": dict(sources), "attempted_healing": dict(attempts), "unattributed_healing": total - sum(sources.values()), "soyo_passive_percent": round(100 * sources["soyo_end_turn_passive"] / total, 2) if total else None}
        result["profiles"][profile] = groups
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("report", type=Path)
    parser.add_argument("--healing", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    raw = json.loads(args.report.read_text(encoding="utf-8"))
    if not raw["complete"]: raise SystemExit("Study is still running; do not summarize a partial sample.")
    project = Path(__file__).resolve().parents[1]
    content = json.loads((project / "data/generated/content.json").read_text(encoding="utf-8"))
    cards = {c["id"]: c for c in content["cards"]}
    roles = {r["id"]: r["name"] for r in content["characters"]}
    enemies = {e["id"]: e for e in content["enemies"]}
    result = {
        "interpretation": "Fixed-seed, two risk policies share the same one-step combat/reward AI. Selection and role differences include AI biases and are not human win rates or causal balance proof.",
        "source_hashes": raw["source_hashes"],
        "source_unchanged": raw["source_hashes"] == raw["source_hashes_after"],
        "driver_unchanged": raw["driver_sha256"] == raw["driver_sha256_after"],
        "parameters": raw["parameters"],
        "profiles": {p: profile_report([r for r in raw["reports"] if r["profile"] == p], cards, roles, enemies) for p in sorted({r["profile"] for r in raw["reports"]})},
    }
    if args.healing:
        result["healing_trace"] = healing_report(json.loads(args.healing.read_text(encoding="utf-8")), raw)
    output = args.output or args.report.with_name(args.report.stem + "_analysis.json")
    output.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    for profile, data in result["profiles"].items():
        print(profile, "wins", data["wins"], "/", data["count"], "diagnostics", data["diagnostics"])
        print("Soyo join:", {k: [v["wins"], v["count"]] for k, v in data["soyo_planned_join_act"].items()})
        print("Deaths:", data["deaths_by_progress_and_kind"])
        print("Boss loss/rounds:", {a: [v["boss"]["net_loss_mean"], v["boss"]["rounds_mean"]] for a, v in data["by_act"].items()})
        print("Normal enemy counts:", {n: [v["count"], v["rounds_mean"], v["net_loss_mean"]] for n, v in data["normal_enemy_count"].items()})
    if "healing_trace" in result: print("Healing instrumentation paired differences:", len(result["healing_trace"]["instrumentation_differences"]))
    print("ANALYSIS=" + str(output))


if __name__ == "__main__":
    main()
