"""Versioned OSM objects to a directed, attributed distance-only graph."""
from collections import Counter, defaultdict
from decimal import Decimal, ROUND_HALF_UP
import hashlib
import json
import math
from pathlib import Path

from pyproj import Geod

GEOD = Geod(ellps="WGS84")
VERSION = "osm-passenger-car-experiment/2"
HIGHWAYS = {"motorway", "trunk", "primary", "secondary", "tertiary", "unclassified",
            "motorway_link", "trunk_link", "primary_link", "secondary_link", "tertiary_link"}
ALLOW = {"yes", "permissive", "designated"}
ANCHORS = {
    "cartagena": {"divipola": "13001", "label": "Cartagena · acceso de diagnóstico La Cordialidad",
                  "requested": [-75.44887488, 10.40723901]},
    "barranquilla": {"divipola": "08001", "label": "Área de Barranquilla · acceso de diagnóstico La Cordialidad",
                     "requested": [-74.83378412, 10.94195082]},
}


def metres(value):
    return int(Decimal(str(value)).quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def access(tags):
    for key in ["motorcar", "motor_vehicle", "vehicle", "access"]:
        if key in tags:
            return tags[key] in ALLOW
    return True


def direction(tags):
    value = tags.get("oneway:motorcar", tags.get("oneway:motor_vehicle", tags.get("oneway")))
    if value is None:
        if tags.get("junction") == "circular":
            raise ValueError("Circular junction requires explicit oneway")
        value = "yes" if tags.get("junction") == "roundabout" or tags.get("highway") == "motorway" else "no"
    if value in {"yes", "1", "true"}:
        return (1,)
    if value in {"-1", "reverse"}:
        return (-1,)
    if value in {"no", "0", "false"}:
        return (1, -1)
    raise ValueError("Unsupported oneway value")


def blocked_node(tags):
    if any(":conditional" in key for key in tags):
        return True
    if not access(tags):
        return True
    barrier = tags.get("barrier")
    if barrier in {None, "toll_booth", "cattle_grid", "border_control"}:
        return False
    if barrier in {"gate", "lift_gate", "sally_port"}:
        return not any(tags.get(k) in ALLOW for k in ["motorcar", "motor_vehicle", "vehicle", "access"])
    if barrier == "height_restrictor":
        try:
            return float(tags["maxheight"]) < 2.0
        except (KeyError, ValueError):
            return True
    return True


def read_capture(folder):
    folder = Path(folder)
    manifest = json.loads((folder / "manifest.json").read_text(encoding="utf-8"))
    if manifest.get("errors") or len(manifest.get("evidence", [])) != 1:
        raise ValueError("Capture must contain one complete successful network response")
    entry = manifest["evidence"][0]
    payload = (folder / "network.json").read_bytes()
    if len(payload) != entry["bytes"] or hashlib.sha256(payload).hexdigest() != entry["sha256"]:
        raise ValueError("OSM capture hash or byte length differs")
    data = json.loads(payload)
    if data.get("remark") or not data.get("osm3s", {}).get("timestamp_osm_base"):
        raise ValueError("Missing network source version or partial query")
    seen = set()
    for item in data["elements"]:
        key = (item["type"], item["id"])
        if key in seen or not item.get("version") or not item.get("timestamp"):
            raise ValueError("OSM objects require unique type/ID, version and timestamp")
        seen.add(key)
    return data, entry, manifest


def build_network(data, anchors=ANCHORS):
    objects = data["elements"]
    nodes = {n["id"]: n for n in objects if n["type"] == "node"}
    ways = {w["id"]: w for w in objects if w["type"] == "way"}
    relations = [r for r in objects if r["type"] == "relation" and r.get("tags", {}).get("type") == "restriction"]
    excluded, admitted = [], {}
    for way_id, way in sorted(ways.items()):
        tags = way.get("tags", {})
        reason = None
        if tags.get("highway") not in HIGHWAYS:
            reason = "outside_explicit_road_profile"
        elif any(":conditional" in key for key in tags) or any(k in tags for k in
                ["access:forward", "access:backward", "motor_vehicle:forward", "motor_vehicle:backward",
                 "motorcar:forward", "motorcar:backward", "reversible"]):
            reason = "unsupported_conditional_or_directional_access"
        elif not access(tags):
            reason = "nonpublic_or_restricted_access"
        elif any(n not in nodes for n in way["nodes"]):
            reason = "missing_source_node"
        else:
            try:
                direction(tags)
            except ValueError:
                reason = "unsupported_oneway"
        if reason:
            excluded.append({"way_id": str(way_id), "reason": reason})
        else:
            admitted[way_id] = way
    used = {n for w in admitted.values() for n in w["nodes"]}
    for n in used:
        p = nodes[n]
        if not all(math.isfinite(p[k]) for k in ["lon", "lat"]) or not -180 <= p["lon"] <= 180 or not -90 <= p["lat"] <= 90:
            raise ValueError("Invalid OSM node coordinate")
    node_usage = Counter(n for w in admitted.values() for n in w["nodes"])
    split = {n for n, count in node_usage.items() if count > 1}
    split.update(n for n in used if nodes[n].get("tags", {}).get("barrier"))
    split.update(m["ref"] for r in relations for m in r["members"] if m["role"] == "via" and m["type"] == "node")
    selected_anchors = {}
    for key, anchor in anchors.items():
        lon, lat = anchor["requested"]
        candidates = [n for n in used if not blocked_node(nodes[n].get("tags", {}))]
        closest = min(candidates, key=lambda n: GEOD.inv(lon, lat, nodes[n]["lon"], nodes[n]["lat"])[2])
        error = GEOD.inv(lon, lat, nodes[closest]["lon"], nodes[closest]["lat"])[2]
        if error > 30:
            raise ValueError(f"Anchor {key} has no source node within 30m")
        split.add(closest)
        selected_anchors[key] = {**anchor, "node_id": str(closest), "offset_m": round(error, 3),
                                 "coordinate": [nodes[closest]["lon"], nodes[closest]["lat"]],
                                 "approval": "diagnostic_access_only_not_city_center"}
    edges = []
    for way_id, way in sorted(admitted.items()):
        refs = way["nodes"]
        cuts = sorted({0, len(refs)-1, *(i for i, n in enumerate(refs) if n in split)})
        for start, end in zip(cuts, cuts[1:]):
            seq = refs[start:end+1]
            if len(seq) < 2:
                continue
            if any(blocked_node(nodes[n].get("tags", {})) for n in seq):
                excluded.append({"way_id": str(way_id), "segment": [start, end], "reason": "blocked_node"})
                continue
            coords = [[nodes[n]["lon"], nodes[n]["lat"]] for n in seq]
            measured = GEOD.line_length(*zip(*coords))
            distance = metres(measured)
            if distance <= 0:
                excluded.append({"way_id": str(way_id), "segment": [start, end], "reason": "submetre_segment"})
                continue
            for d in direction(way.get("tags", {})):
                forward = d == 1
                edges.append({"id": f"osm:{way_id}:v{way['version']}:{start}:{end}:{d}",
                              "from": str(seq[0] if forward else seq[-1]),
                              "to": str(seq[-1] if forward else seq[0]), "distance_m": distance,
                              "measured_m": measured, "way_id": str(way_id), "way_version": way["version"],
                              "node_sequence": [str(n) for n in (seq if forward else list(reversed(seq)))],
                              "geometry": coords if forward else list(reversed(coords)),
                              "source_segment_indices": [start, end], "name": way.get("tags", {}).get("name"),
                              "ref": way.get("tags", {}).get("ref")})
    graph_nodes = {n for edge in edges for n in [edge["from"], edge["to"]]}
    if any(a["node_id"] not in graph_nodes for a in selected_anchors.values()):
        raise ValueError("Selected anchor does not have usable graph edges")
    return {"contract_version": VERSION, "source_data_timestamp": data.get("osm3s", {}).get("timestamp_osm_base"),
            "nodes": [{"id": n, "longitude": nodes[int(n)]["lon"], "latitude": nodes[int(n)]["lat"],
                       "source_version": nodes[int(n)]["version"]} for n in sorted(graph_nodes)],
            "edges": edges, "anchors": selected_anchors, "excluded": excluded,
            "relations": relations, "source_nodes": nodes, "source_ways": ways}


def compile_restrictions(graph):
    """Compile via-node rules and single-via-way no-U-turns; reject other via-way rules."""
    edges = graph["edges"]
    outgoing, incoming, way_edges = defaultdict(list), defaultdict(list), defaultdict(list)
    for e in edges:
        outgoing[e["from"]].append(e)
        incoming[e["to"]].append(e)
        way_edges[e["way_id"]].append(e)
    patterns, reviews = [], []
    for relation in graph["relations"]:
        rid, tags = str(relation["id"]), relation["tags"]
        restriction = tags.get("restriction:motorcar", tags.get("restriction:motor_vehicle", tags.get("restriction")))
        members = relation["members"]
        f = [str(m["ref"]) for m in members if m["role"] == "from" and m["type"] == "way"]
        t = [str(m["ref"]) for m in members if m["role"] == "to" and m["type"] == "way"]
        via = [m for m in members if m["role"] == "via"]
        if any(":conditional" in k for k in tags) or len(f) != 1 or len(t) != 1 or len(via) != 1:
            raise ValueError(f"Unsupported restriction structure {rid}")
        if any(v in {"motorcar", "motor_vehicle", "vehicle"} for v in tags.get("except", "").split(";")):
            reviews.append({"relation_id": rid, "status": "vehicle_explicitly_excepted"})
            continue
        if not restriction or not restriction.startswith(("no_", "only_")):
            raise ValueError(f"Unsupported restriction kind {rid}")
        additions = []
        if via[0]["type"] == "node":
            v = str(via[0]["ref"])
            arrivals = [e for e in incoming[v] if e["way_id"] == f[0]]
            departures = outgoing[v]
            for a in arrivals:
                allowed = [e for e in departures if e["way_id"] == t[0]]
                if restriction.endswith("u_turn") and f == t:
                    allowed = [e for e in allowed if e["to"] == a["from"] and
                               e["node_sequence"] == list(reversed(a["node_sequence"]))]
                blocked = allowed if restriction.startswith("no_") else [e for e in departures if e not in allowed]
                additions.extend([a["id"], b["id"]] for b in blocked)
        elif via[0]["type"] == "way":
            if restriction != "no_u_turn":
                raise ValueError(f"Unsupported via-way restriction kind {rid}: {restriction}")
            via_way = str(via[0]["ref"])
            # Walk each oriented via way in source order, never branch or reverse mid-way.
            for a in way_edges[f[0]]:
                starts = [e for e in way_edges[via_way] if e["from"] == a["to"]]
                for first in starts:
                    path, current, seen = [a["id"], first["id"]], first, {first["id"]}
                    while True:
                        targets = [e for e in outgoing[current["to"]] if e["way_id"] == t[0]]
                        if targets:
                            blocked = targets if restriction.startswith("no_") else [
                                e for e in outgoing[current["to"]] if e not in targets]
                            additions.extend(path + [e["id"]] for e in blocked)
                            break
                        continuations = [e for e in outgoing[current["to"]] if e["way_id"] == via_way
                                         and e["id"] not in seen and e["to"] != current["from"]]
                        if not continuations:
                            # The corresponding direction or target is absent from this admitted subgraph.
                            if restriction.startswith("only_"):
                                additions.extend(path + [e["id"]] for e in outgoing[current["to"]])
                            break
                        if len(continuations) != 1:
                            raise ValueError(f"Ambiguous via-way restriction {rid}")
                        if restriction.startswith("only_"):
                            additions.extend(path + [e["id"]] for e in outgoing[current["to"]] if e not in continuations)
                        current = continuations[0]
                        seen.add(current["id"])
                        path.append(current["id"])
        else:
            raise ValueError("Unsupported via member")
        for seq in additions:
            patterns.append({"relation_id": rid, "edge_ids": seq})
        reviews.append({"relation_id": rid, "status": "compiled" if additions else "no_admitted_transition",
                        "restriction": restriction, "forbidden_path_count": len(additions)})
    return patterns, reviews
