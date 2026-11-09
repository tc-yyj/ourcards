"""Summarize deterministic balance observations without treating bot wins as tests."""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
from statistics import mean, median


def avg(values):
    values = list(values)
    return round(mean(values), 2) if values else None


def percentage(numerator, denominator):
    return round(100 * numerator / denominator, 1) if denominator else None


def battle_summary(battles):
    return {
        "count": len(battles),
        "victories": sum(b["result"] == "win" for b in battles),
        "mean_rounds": avg(b["rounds"] for b in battles),
        "median_rounds": median([b["rounds"] for b in battles]) if battles else None,
        "max_rounds": max((b["rounds"] for b in battles), default=None),
        "mean_entry_hp": avg(b["entry_hp"] for b in battles),
        "mean_exit_hp": avg(b["exit_hp"] for b in battles),
        "mean_net_hp_loss": avg(b["net_hp_loss"] for b in battles),
        "mean_raw_damage_taken": avg(b.get("stats", {}).get("damage_taken", 0) for b in battles),
        "mean_combat_healing": avg(b.get("stats", {}).get("healing", 0) for b in battles),
        "mean_cards_played": avg(b["actions"] for b in battles),
        "mean_bonds": avg(b.get("stats", {}).get("bonds", 0) for b in battles),
        "mean_idle_turns": avg(b.get("idle_turns", 0) for b in battles),
        "mean_records_used": avg(b.get("stats", {}).get("records", 0) for b in battles),
        "pressure_fights": sum(b.get("pressure_turns", 0) > 0 for b in battles),
        "phase_two_fights": sum(b.get("phase_two_turns", 0) > 0 for b in battles),
        "mean_phase_two_turns": avg(b.get("phase_two_turns", 0) for b in battles),
        "mean_records_at_entry": avg(len(b["records_at_entry"]) for b in battles if "records_at_entry" in b),
        "mean_record_use_log": avg(len(b["record_use_log"]) for b in battles if "record_use_log" in b),
        "mean_wasted_energy_per_round": avg(b.get("wasted_energy", 0) / max(1, b["rounds"]) for b in battles),
        "action_limit_hits": sum(b.get("action_limit_hits", 0) for b in battles),
        "mean_loot_healing": avg(b["loot_healing"] for b in battles if "loot_healing" in b),
    }


def run_summary(runs):
    victories = sum(r["outcome"] == "victory" for r in runs)
    battles = [b for r in runs for b in r["battles"]]
    return {
        "count": len(runs),
        "victories": victories,
        "victory_percent": percentage(victories, len(runs)),
        "outcomes": dict(Counter(r["outcome"] for r in runs)),
        "mean_final_deck_size": avg(len(r["final_deck"]) for r in runs),
        "mean_final_hp_if_victory": avg(r["hp"] for r in runs if r["outcome"] == "victory"),
        "mean_nodes": avg(len(r["nodes"]) for r in runs),
        "mean_battles": round(len(battles) / len(runs), 2) if runs else None,
        "mean_map_healing": avg(sum(max(0, s["hp_gain"]) for s in r["support"]) for r in runs),
        "mean_map_hp_cost": avg(sum(max(0, -s["hp_gain"]) for s in r["support"]) for r in runs),
        "mean_map_hp_change": avg(sum(s["hp_gain"] for s in r["support"]) for r in runs),
        "mean_loot_healing": avg(sum(b.get("loot_healing", 0) for b in r["battles"]) for r in runs),
        "mean_combat_healing": avg(sum(b.get("stats", {}).get("healing", 0) for b in r["battles"]) for r in runs),
        "death_locations": dict(Counter(f"n{r['battles'][-1]['progress']}:{r['battles'][-1]['kind']}" for r in runs if r["outcome"] == "defeat" and r["battles"])),
        "all_battles": battle_summary(battles),
    }


def profile_summary(runs, card_names, role_names):
    result = run_summary(runs)
    result["by_starter"] = {
        role_names.get(role, role): run_summary([r for r in runs if r["starter"] == role])
        for role in sorted({r["starter"] for r in runs})
    }
    teams = sorted({tuple(sorted(r["planned_party"])) for r in runs})
    result["by_planned_team"] = {
        " / ".join(role_names.get(role, role) for role in team): run_summary([r for r in runs if tuple(sorted(r["planned_party"])) == team])
        for team in teams
    }
    result["with_soyo"] = run_summary([r for r in runs if "0203101" in r["planned_party"]])
    result["without_soyo"] = run_summary([r for r in runs if "0203101" not in r["planned_party"]])
    all_battles = [b for r in runs for b in r["battles"]]
    result["by_stage"] = {}
    for stage in (1, 2, 3):
        battles = [b for b in all_battles if b["stage"] == stage]
        result["by_stage"][str(stage)] = {
            "all": battle_summary(battles),
            "boss": battle_summary([b for b in battles if b["kind"] == "boss"]),
            "elite": battle_summary([b for b in battles if b["kind"] == "elite"]),
            "normal": battle_summary([b for b in battles if b["kind"] == "battle"]),
            "event": battle_summary([b for b in battles if b["kind"] == "event"]),
            "map_hp_change": sum(s["hp_gain"] for r in runs for s in r["support"] if s["stage"] == stage),
        }
    formations = defaultdict(list)
    for battle in all_battles:
        formation = "+".join(sorted(enemy["id"] for enemy in battle["enemies"]))
        formations[f"stage{battle['stage']}:{formation}"].append(battle)
    result["enemy_formations"] = {key: battle_summary(group) for key, group in sorted(formations.items())}
    offered, taken, played, seen = (Counter() for _ in range(4))
    reward_decisions = Counter()
    for run in runs:
        for reward in run["rewards"]:
            offered.update(reward["candidates"])
            if reward["chosen"]:
                taken[reward["chosen"]] += 1
                reward_decisions[f"index_{reward['candidates'].index(reward['chosen'])}"] += 1
            else:
                reward_decisions["skip"] += 1
        for battle in run["battles"]:
            played.update(battle["played_cards"])
            seen.update(battle["seen_cards"])
    cards = set(offered) | set(taken) | set(played) | set(seen)
    result["card_choices"] = {
        card: {"name": card_names.get(card, card), "offered": offered[card], "taken": taken[card], "take_percent": percentage(taken[card], offered[card]), "played": played[card], "seen_unique_per_battle": seen[card], "plays_per_100_card_plays": percentage(played[card], sum(played.values()))}
        for card in sorted(cards)
    }
    result["reward_decisions"] = dict(reward_decisions)
    result["event_choices"] = dict(Counter(f"{s.get('id', '')}:{s.get('option', '')}" for r in runs for s in r["support"] if s["kind"] == "event"))
    result["rest_choices"] = dict(Counter(s.get("option", "") for r in runs for s in r["support"] if s["kind"] == "rest"))
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("report", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    raw = json.loads(args.report.read_text(encoding="utf-8"))
    project = Path(__file__).resolve().parents[1]
    content = json.loads((project / "data/generated/content.json").read_text(encoding="utf-8"))
    card_names = {card["id"]: card["name"] for card in content["cards"]}
    role_names = {role["id"]: role["name"] for role in content["characters"]}
    result = {
        "complete": raw["complete"],
        "source_hashes": raw["source_hashes"],
        "driver_sha256": raw.get("driver_sha256"),
        "driver_unchanged": (raw["driver_sha256"] == raw["driver_sha256_after"]) if raw.get("driver_sha256") and raw.get("driver_sha256_after") else None,
        "source_features": raw.get("source_features", {}),
        "source_unchanged": raw["source_hashes"] == raw["source_hashes_after"],
        "parameters": raw["parameters"],
        "total_runs": raw["runs"],
        "profiles": {profile: profile_summary([r for r in raw["reports"] if r["profile"] == profile], card_names, role_names) for profile in sorted({r["profile"] for r in raw["reports"]})},
    }
    output = args.output or args.report.with_name(args.report.stem + "_summary.json")
    output.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"SOURCE_UNCHANGED={result['source_unchanged']} COMPLETE={result['complete']} RUNS={result['total_runs']}")
    for profile, data in result["profiles"].items():
        print(f"PROFILE={profile} WINS={data['victories']}/{data['count']} WITHOUT_SOYO={data['without_soyo']['victories']}/{data['without_soyo']['count']} MEAN_DECK={data['mean_final_deck_size']}")
        print("STARTERS=" + json.dumps({role: [group["victories"], group["count"]] for role, group in data["by_starter"].items()}, ensure_ascii=False))
        print("BOSSES=" + json.dumps({stage: {key: group['boss'][key] for key in ("count", "mean_rounds", "mean_entry_hp", "mean_exit_hp", "mean_net_hp_loss")} for stage, group in data["by_stage"].items()}, ensure_ascii=False))
        print("CHOICES=" + json.dumps(data["reward_decisions"]))
        best = sorted((card for card in data["card_choices"].values() if card["offered"] >= 20), key=lambda card: (-card["take_percent"], -card["offered"]))
        print("MOST_SELECTED=" + json.dumps(best[:8], ensure_ascii=False))
        print("LEAST_SELECTED=" + json.dumps(best[-8:], ensure_ascii=False))
    print(f"SUMMARY={output}")


if __name__ == "__main__":
    main()
