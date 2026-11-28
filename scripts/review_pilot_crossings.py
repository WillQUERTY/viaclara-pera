"""Review four crossings of the 2026-11-27 pilot. Run from the PERA root."""
import argparse
import hashlib
import json
import sqlite3
from datetime import datetime, timezone
from pathlib import Path

from pyproj import Geod
from storage.consolidate import uid, canonical
from storage.db import connect, migrate, transaction

DAY = "2026-11-27"
VERSION = "caribe-booth-review/1"
DATA = Path("data/raw/postes_9006_piloto")
DIRECTED = Path("data/validation/pilot_caribe_2026-11-27/directed")
GEOD = Geod(ellps="WGS84")
# Curated IDs of the captured carriageways, stable for this specific review.
DOSSIER = {"12997684783": ("BAYUNCA", "102", "141", 19), "2965267638": ("BAYUNCA", "102", "141", 19),
           "11432748534": ("GALAPA", "122", "140", 101), "11432748533": ("GALAPA", "122", "140", 101)}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def measure(a, b):
    return GEOD.inv(*a, *b)[2]


def observation(c, namespace, key):
    rows = c.execute("""SELECT o.*,r.document_id,r.locator,r.payload_json FROM station_observation o
        JOIN source_record r USING(record_id) WHERE namespace_id=? AND external_key=?""", (namespace, key)).fetchall()
    require(len(rows) == 1, "Observation missing or ambiguous: " + key)
    return rows[0]


def reconcile(c, raw_dir):
    manifest = json.loads((raw_dir / "postes_manifest.json").read_bytes())
    raw = (raw_dir / "postes_9006.json").read_bytes()
    require(digest(raw) == manifest["sha256"] and len(raw) == manifest["bytes"], "Altered INVÍAS capture")
    payload = json.loads(raw)
    require(payload["spatialReference"]["wkid"] == 4326 and not payload.get("exceededTransferLimit"), "Unexpected post CRS or truncation")
    posts = {}
    for f in payload["features"]:
        a = f["attributes"]
        require(a["codigotramo"] == "9006" and a["postereferencia"] not in posts, "Wrong road or ambiguous PR")
        posts[a["postereferencia"]] = (f["geometry"]["x"], f["geometry"]["y"])
    require(set(posts) == {19, 20, 101, 102}, "Expected four reference posts")
    report = json.loads((DIRECTED / "report.json").read_bytes())
    rev = report["revision_id"]
    row = c.execute("SELECT status,content_sha256 FROM routing_revision WHERE revision_id=?", (rev,)).fetchone()
    require(row and row["status"] == "draft" and row["content_sha256"] == report["snapshot_sha256"], "Revision mismatch")
    registry = json.loads(Path("data/reviews/pilot_caribe_2026-11-27.json").read_bytes())
    law = next(r for r in registry["pdf_reviews"] if r.get("document_number") == "20263040027835")
    pdf = c.execute("SELECT * FROM source_document WHERE content_sha256=?", (law["reviewed_sha256"],)).fetchone()
    require(pdf and digest(Path(pdf["relative_path"]).read_bytes()) == law["reviewed_sha256"], "Signed resolution hash mismatch")
    results = []
    for route in report["routes"]:
        visits = []
        for barrier in route["source_toll_barriers"]:
            key = barrier["osm_node_id"]
            name, ani_id, invias_id, pr = DOSSIER[key]
            osm = observation(c, "osm.node", key)
            ani = observation(c, "ani.station", ani_id)
            inv = observation(c, "invias.station", invias_id)
            station = uid("station", "ani", ani_id)
            for obs in (ani, inv):
                require(c.execute("SELECT 1 FROM current_station_identifier WHERE assignment_id=? AND station_id=?",
                                  (obs["assignment_id"], station)).fetchone(), "Government identity has changed")
            attrs = json.loads(ani["payload_json"])["attributes"]
            require(attrs["Nombre"].upper() == name and attrs["CodVia"] == inv["road_code_text"] == "9006"
                    and inv["direction_text"].casefold().startswith("ambos sentidos"), "Unverified corridor/direction")
            if name == "GALAPA":
                require(attrs["Municipio"].upper() == "BARANOA", "Municipality cross-check failed")
            coord = (osm["longitude"], osm["latitude"])
            lo, hi = measure(coord, posts[pr]), measure(coord, posts[pr+1])
            span = measure(posts[pr], posts[pr+1])
            require(lo < span and hi < span and lo + hi - span < 60, "Booth outside expected PR bracket")
            offset = measure(coord, (inv["longitude"], inv["latitude"]))
            require(offset < 125, "Official station coordinate outside pilot review window")
            gnode = uid("graph-node", "osm", key)
            require(route["node_ids"].count(gnode) == 1, "Missing or repeated control on this reviewed journey")
            i = route["node_ids"].index(gnode)
            require(i > 0, "Booth at origin needs a different crossing review")
            edge = route["edge_ids"][i-1]
            source = c.execute("""SELECT e.from_node_id,e.to_node_id,r.payload_json,r.document_id,r.locator
                FROM revision_edge e JOIN source_record r ON e.evidence_record_id=r.record_id
                WHERE revision_id=? AND edge_id=? AND active=1""", (rev,edge)).fetchone()
            require(source and source["from_node_id"] == route["node_ids"][i-1] and source["to_node_id"] == gnode,
                    "Incoming edge is inconsistent with the reported crossing")
            way = json.loads(source["payload_json"])
            tags = way["tags"]
            require(int(key) in way["nodes"] and tags.get("toll") == tags.get("oneway") == "yes"
                    and tags.get("ref") == "90", "Missing toll carriageway evidence")
            legal = next(r for r in registry["caribe_category_I"] if r["name"] == name)
            prices = c.execute("""SELECT * FROM current_approved_tariff_reference WHERE station_id=? AND category_code='I'
                AND scheme_id='scheme:caribe:2026' AND scope_kind='review_date' AND reviewed_for_date=?""",
                (station, DAY)).fetchall()
            require(len(prices) == 1 and prices[0]["amount_cop_cent"] == legal["amount_cop"]*100
                    and int(legal["pr"].split("+")[0]) == pr, "Tariff or official PR mismatch")
            visits.append({"osm_node":key, "osm_label":osm["source_name"], "official_station":name,
                "station_id":station, "edge_id":edge, "osm_way_id":way["id"], "ani_municipality":attrs["Municipio"],
                "resolution_pr":legal["pr"], "distance_to_invias_point_m":round(offset,1),
                "pr_bracket":[pr,pr+1], "distance_to_posts_m":[round(lo,1),round(hi,1)],
                "reference_id":prices[0]["reference_id"], "amount_cop_cent":prices[0]["amount_cop_cent"],
                "evidence":[[obs["document_id"],obs["locator"]] for obs in (ani,inv,osm,source)]
                            + [[pdf["document_id"],"p. "+str(legal["pdf_page"])]]})
        results.append({"origin":route["origin"], "destination":route["destination"], "crossings":visits,
            "reviewed_crossings_cop_cent":sum(v["amount_cop_cent"] for v in visits), "whole_trip_tolls_cop_cent":None})
    require(len(results)==2 and {r["origin"] for r in results}=={"cartagena","barranquilla"} and
            sorted(v["osm_node"] for r in results for v in r["crossings"])==sorted(DOSSIER)
            and all({v["official_station"] for v in r["crossings"]}=={"BAYUNCA","GALAPA"} for r in results),
            "Reviewed journey scope changed")
    return {"review_date":DAY,"vehicle":"ordinary category I","revision_id":rev,"snapshot_sha256":row["content_sha256"],
            "source_pr_sha256":manifest["sha256"],"coverage":"reviewed_crossings_only","routes":results}, manifest


def persist(c, result, manifest):
    # Apply the four reviewed assignments atomically. Source observations retain their original mapping.
    batch_hash = digest(canonical(result).encode())
    batch = uid("batch", VERSION, batch_hash)
    if c.execute("SELECT 1 FROM import_batch WHERE batch_id=?", (batch,)).fetchone():
        return
    now = datetime.now(timezone.utc).isoformat()
    c.execute("INSERT INTO import_batch VALUES(?,?,?,?)",(batch,batch_hash,VERSION,now))
    pub = uid("publisher","invias")
    source = uid("source","invias","postes-9006")
    c.execute("INSERT INTO source_dataset VALUES(?,?,?,?,?,?)",(source,pub,"Postes de referencia",manifest["url"].split("/query?")[0],None,None))
    doc = uid("document",source,manifest["sha256"])
    c.execute("INSERT INTO source_document VALUES(?,?,?,?,?,?,?,?,?,?,?)",
        (doc,source,batch,manifest["url"],manifest["retrieved_at"],now,(DATA/"postes_9006.json").as_posix(),
         manifest["sha256"],manifest["bytes"],"application/json",None))
    for route in result["routes"]:
        for v in route["crossings"]:
            key=v["osm_node"]
            review=uid("review",batch,key)
            c.execute("INSERT INTO review VALUES(?,?,?,?,?,?)",(review,"approved",DAY,"PERA · revisión del piloto",
                      canonical({"scope":"station identity and reviewed crossing","revision":result["revision_id"],
                                 "origin":route["origin"],"destination":route["destination"],**v}),doc))
            for document,locator in v["evidence"]+[[doc,"9006 PR "+str(pr)] for pr in v["pr_bracket"]]:
                c.execute("INSERT INTO review_evidence VALUES(?,?,?)",(review,document,locator))
            c.execute("INSERT INTO station_identifier_assignment VALUES(?,?,?,?,?,NULL)",
                      (uid("assignment",review),"osm.node",key,v["station_id"],review))
            c.execute("INSERT INTO reviewed_crossing VALUES(?,?,?,?,?,?,?)",
                      (review,result["revision_id"],v["edge_id"],uid("graph-node","osm",key),
                       uid("assignment",review),v["station_id"],v["reference_id"]))


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--raw-dir",type=Path,default=DATA)
    p.add_argument("--database",type=Path,default=Path("data/pera.sqlite3"))
    p.add_argument("--report",type=Path,default=DIRECTED/"reviewed_crossings.json")
    p.add_argument("--apply",action="store_true")
    args=p.parse_args()
    c=connect(args.database) if args.apply else sqlite3.connect(args.database.resolve().as_uri()+"?mode=ro",uri=True)
    c.row_factory=sqlite3.Row
    try:
        if args.apply:
            migrate(c)
            with transaction(c):
                result,manifest=reconcile(c,args.raw_dir)
                persist(c,result,manifest)
        else:
            result,_=reconcile(c,args.raw_dir)
        args.report.write_text(json.dumps(result,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
        print([(r["origin"],r["reviewed_crossings_cop_cent"]) for r in result["routes"]])
    finally:
        c.close()


if __name__=="__main__":
    main()
