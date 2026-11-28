"""Reproduce the dated ANI/INVIAS inventory check on both exact pilot journeys."""
import argparse
import hashlib
import json
import math
import sqlite3
from pathlib import Path

from pyproj import Transformer

BASE = Path("data/raw/20261127T232103707699Z")
DIRECTED = Path("data/validation/pilot_caribe_2026-11-27/directed")
PROJECT = Transformer.from_crs(4326, 9377, always_xy=True)
# A deliberately wide search around the complete line. Passage requires separate evidence.
BUFFER_M = 2000
KNOWN = {("ANI", "102"): "BAYUNCA", ("INVÍAS", "141"): "BAYUNCA",
         ("ANI", "122"): "GALAPA", ("INVÍAS", "140"): "GALAPA"}
HANDOVER = "https://wwwold.ani.gov.co/desde-este-22-de-julio-el-proyecto-ip-autopistas-del-caribe-corredor-de-carga-cartagena-barranquilla"


def check(ok, message):
    if not ok:
        raise ValueError(message)


def load_inventory():
    manifest = json.loads((BASE / "manifest.json").read_bytes())["evidence"]
    files = {Path(e["path"]).name: e for e in manifest}
    used = {}

    def load(name):
        entry = files[name]
        raw = (BASE / name).read_bytes()
        check(hashlib.sha256(raw).hexdigest() == entry["sha256"], "Inventory hash mismatch: " + name)
        used[name] = {"url": entry["url"], "sha256": entry["sha256"]}
        return json.loads(raw)

    observations = []
    object_ids = []
    for name in sorted(n for n in files if n.startswith("ani_peajes_page")):
        for feature in load(name)["features"]:
            a, g = feature["attributes"], feature["geometry"]
            object_ids.append(a["OBJECTID"])
            observations.append(dict(source="ANI", key=str(a["IdPea"]), name=a["Nombre"], road=a["CodVia"],
                                     state=a["Estado"], point=[g["x"],g["y"]], document=name, locator=a["OBJECTID"]))
    expected = load("ani_peajes_ids.json")["objectIds"]
    check(sorted(object_ids) == sorted(expected) == sorted(load("ani_peajes_ids_after.json")["objectIds"])
          and len(set(expected)) == len(expected), "Incomplete ANI inventory")
    before = len(observations)
    for name in sorted(n for n in files if n.startswith("invias_peajes_page")):
        for i, row in enumerate(load(name)):
            observations.append(dict(source="INVÍAS", key=row.get("c_digo_peaje"), name=row["nombre_peaje"],
                                     road=row.get("c_digo_tramo"), direction=row.get("sentido"),
                                     point=row["point"]["coordinates"], document=name, locator=i))
    check(len(observations)-before == int(load("invias_peajes_count.json")[0]["count"])
          == int(load("invias_peajes_count_after.json")[0]["count"]), "Incomplete INVÍAS inventory")
    return observations, used


def nearest(point, segments):
    x,y = PROJECT.transform(*point, errcheck=True)
    distance = math.inf
    for (a,b),(c,d),edge_id in segments:
        dx,dy = c-a,d-b
        denom = dx*dx+dy*dy
        t = max(0,min(1,((x-a)*dx+(y-b)*dy)/denom)) if denom else 0
        error = math.hypot(x-a-t*dx,y-b-t*dy)
        if error < distance:
            distance, nearest_edge = error, edge_id
    return distance,nearest_edge


def audit(c):
    points, inputs = load_inventory()
    report = json.loads((DIRECTED/"report.json").read_bytes())
    reviewed = json.loads((DIRECTED/"reviewed_crossings.json").read_bytes())
    geo = json.loads((DIRECTED/"routes.geojson").read_bytes())
    rev = report["revision_id"]
    saved_hash = c.execute("SELECT content_sha256 FROM routing_revision WHERE revision_id=?", (rev,)).fetchone()[0]
    check(rev == reviewed["revision_id"] and saved_hash == reviewed["snapshot_sha256"] == report["snapshot_sha256"],
          "Review refers to different snapshot")
    check(reviewed["review_date"]=="2026-11-27" and reviewed["vehicle"]=="ordinary category I","Review scope changed")
    answers = []
    for route in report["routes"]:
        origin,dest=route["origin"],route["destination"]
        def same(r):
            return r["origin"]==origin and r["destination"]==dest
        review, = (r for r in reviewed["routes"] if same(r))
        feature, = (f for f in geo["features"] if same(f["properties"]))
        chain, segments, tagged_blocks = [], [], []
        previous_toll = False
        for edge_id in route["edge_ids"]:
            geom,way = c.execute("""SELECT geometry_json,payload_json FROM revision_edge
                JOIN source_record ON evidence_record_id=record_id
                WHERE revision_id=? AND edge_id=?""",(rev,edge_id)).fetchone()
            xy = json.loads(geom)["coordinates"]
            check(not chain or chain[-1]==xy[0],"Break in route geometry")
            chain.extend(xy[1:] if chain else xy)
            projected = list(PROJECT.itransform(xy,errcheck=True))
            segments.extend((a,b,edge_id) for a,b in zip(projected,projected[1:]))
            tags=json.loads(way)["tags"]
            toll=tags.get("toll")=="yes"
            if toll:
                if not previous_toll:
                    tagged_blocks.append([])
                tagged_blocks[-1].append(edge_id)
            previous_toll=toll
        check(chain==feature["geometry"]["coordinates"], "GeoJSON differs from persisted ordered edges")
        ranked=[]
        for row in points:
            dist,edge_id=nearest(row["point"],segments)
            ranked.append({**row,"min_distance_m":round(dist,2),"nearest_edge":edge_id})
        ranked.sort(key=lambda item:item["min_distance_m"])
        hits=[r for r in ranked if r["min_distance_m"]<=BUFFER_M]
        visit_names=[v["official_station"] for v in review["crossings"]]
        check(sorted(visit_names)==["BAYUNCA","GALAPA"],"Crossings changed")
        check(len(tagged_blocks)==2 and all(sum(v["edge_id"] in b for v in review["crossings"])==1 for b in tagged_blocks),
              "Unexplained tagged toll zone")
        for r in hits:
            k=(r["source"],r["key"])
            if k in KNOWN:
                check(r["name"].upper()==KNOWN[k] and r["road"]=="9006","Station dossier changed")
                if r["source"]=="INVÍAS":
                    check((r["direction"] or "").lower().startswith("ambos sentidos"),"Direction changed")
                r["decision"]="reviewed_charge"
            elif k==("ANI","215") and r["name"]=="ARROYO DE PIEDRA" and r["state"]=="Suspendido":
                r["decision"]="excluded_suspended_and_absent_from_operating_handover"
            else:
                raise ValueError("Additional candidate requires review: "+str(r))
        check(len(hits)==5 and {(r["source"],r["key"]) for r in hits}==set(KNOWN)|{("ANI","215")},
              "Inventory candidates changed")
        total=sum(v["amount_cop_cent"] for v in review["crossings"])
        answers.append({"origin":origin,"destination":dest,"edge_count":len(route["edge_ids"]),
                        "segments_checked":len(segments),"geometry_sha256":hashlib.sha256(json.dumps(chain).encode()).hexdigest(),
                        "charges_in_order":visit_names,"ordinary_tolls_cop_cent":total,
                        "inventory_rows_by_distance":ranked})
    check(sorted((r["origin"],r["destination"]) for r in answers)==[("barranquilla","cartagena"),("cartagena","barranquilla")],
          "Expected outbound and return journeys")
    return {"status":"confirmed_against_captured_official_inventories","revision_id":rev,
            "snapshot_sha256":saved_hash,"date":reviewed["review_date"],"category":reviewed["vehicle"],
            "screen_radius_m":BUFFER_M,"screen_crs":"EPSG:9377","inventory_inputs":inputs,
            "observation_counts":{s:sum(r["source"]==s for r in points) for s in ("ANI","INVÍAS")},
            "operating_handover_source":HANDOVER,"scope":"two saved journeys only",
            "routes":answers}


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--output",type=Path,default=DIRECTED/"official_toll_coverage.json")
    args=p.parse_args()
    database=Path("data/pera.sqlite3").resolve()
    c=sqlite3.connect(database.as_uri()+"?mode=ro",uri=True)
    try:
        result=audit(c)
    finally:
        c.close()
    args.output.write_text(json.dumps(result,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
    print(result["observation_counts"])
    for r in result["routes"]:
        print(r["origin"],r["edge_count"],r["segments_checked"],r["ordinary_tolls_cop_cent"],
              [(v["name"],v["min_distance_m"]) for v in r["inventory_rows_by_distance"][:6]])
