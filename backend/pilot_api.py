"""Local PERA mobile API. Start with: python -m backend.pilot_api"""
import argparse
from contextlib import closing
import hashlib
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import sqlite3
import sys
from urllib.parse import parse_qs, urlsplit

from storage.paths import ROOT

DATA = ROOT / "data/validation/pilot_caribe_2026-11-27/directed"
DIRECTIONS = {"ida": ("cartagena", "barranquilla"), "vuelta": ("barranquilla", "cartagena")}


def read(name):
    return json.loads((DATA / name).read_bytes())


def require(condition, message):
    if not condition:
        raise ValueError(message)


class Pilot:
    def __init__(self):
        sys.path.insert(0, str(ROOT / ".local/routing_build/Release"))
        import pera_routing as native
        require(native.source_sha256 == hashlib.sha256((ROOT/"core_cpp/routing_graph.cpp").read_bytes()).hexdigest(),
                "Recompilar el motor C++")
        raw = (DATA/"snapshot.json").read_bytes().rstrip(b"\r\n")
        graph = json.loads(raw)
        report = read("report.json")
        coverage = read("official_toll_coverage.json")
        self.revision = graph["revision_id"]
        self.day = coverage["date"]
        require(coverage["status"] == "confirmed_against_captured_official_inventories"
                and coverage["category"] == "ordinary category I" and self.day == "2026-11-27"
                and coverage["revision_id"] == report["revision_id"] == self.revision
                and hashlib.sha256(raw).hexdigest() == coverage["snapshot_sha256"] == report["snapshot_sha256"],
                "La revisión y la cobertura no coinciden")
        self.engine = native.Graph([n["id"] for n in graph["nodes"]],
                    [native.Edge(e["id"], e["from"], e["to"], e["distance_m"]) for e in graph["edges"]],
                    [],graph["forbidden_paths"])
        import pera_trip
        self.estimate = pera_trip.estimate
        self.lengths = {e["id"]: e["distance_m"] for e in graph["edges"]}
        references = json.loads((DATA.parent / "driving_reference_report.json").read_bytes())
        self.speeds = {r["id"]: (r["distance_m"], r["estimated_duration_s"])
                       for r in references["records"] if r["accepted_as_external_model_reference"]}
        self.sum_crossings = native.reviewed_tolls
        self.journeys = {(r["origin"],r["destination"]): r for r in report["routes"]}
        self.coverage = {(r["origin"],r["destination"]): r for r in coverage["routes"]}
        self.lines = {}
        db_file = Path(os.environ.get("PERA_DB_PATH") or (ROOT / "data/pera.sqlite3")).resolve()
        with closing(sqlite3.connect(db_file.as_uri()+"?mode=ro",uri=True)) as conn:
            conn.row_factory=sqlite3.Row
            for journey in self.journeys.values():
                for edge in journey["edge_ids"]:
                    if edge not in self.lines:
                        row = conn.execute("SELECT geometry_json FROM revision_edge WHERE revision_id=? AND edge_id=?",
                                           (self.revision,edge)).fetchone()
                        self.lines[edge] = json.loads(row[0])["coordinates"]
            rows=conn.execute("""SELECT c.incoming_edge_id edge, s.display_name name, t.amount_cop_cent cents,
                            n.longitude lon,n.latitude lat
                FROM reviewed_crossing c JOIN current_approved_tariff_reference t USING(reference_id,station_id)
                JOIN toll_station s USING(station_id) JOIN revision_node n
                ON n.revision_id=c.revision_id AND n.node_id=c.arrival_node_id
                WHERE c.revision_id=? AND t.scheme_id='scheme:caribe:2026' AND t.category_code='I'
                AND t.reviewed_for_date=?""",(self.revision,self.day)).fetchall()
            self.booths = {r["edge"]:dict(r) for r in rows}
        self.prices = {key:b["cents"] for key,b in self.booths.items()}
        # Validate both complete responses before opening the listening socket.
        for direction in DIRECTIONS:
            self.route(direction)

    def route(self, direction, efficiency=None, price=None):
        pair=DIRECTIONS[direction]
        audited=self.journeys[pair]
        coverage=self.coverage[pair]
        path=self.engine.shortest_distance(audited["node_ids"][0],audited["node_ids"][-1])
        edges=path.edge_ids
        require(path.found and edges==audited["edge_ids"] and path.distance_m==audited["distance_m"],
                "El recorrido calculado ha cambiado desde la auditoría")
        coordinates=[]
        for edge in edges:
            line=self.lines[edge]
            require(not coordinates or coordinates[-1]==line[0],"Geometría discontinua")
            coordinates.extend(line[1:] if coordinates else line)
        require(hashlib.sha256(json.dumps(coordinates).encode()).hexdigest()==coverage["geometry_sha256"],
                "La geometría difiere de la auditada")
        charged,total=self.sum_crossings(edges,self.prices)
        tolls=[self.booths[edge] for edge in charged]
        require([t["name"].upper() for t in tolls]==coverage["charges_in_order"] and total==coverage["ordinary_tolls_cop_cent"],
                "Los pasos o tarifas difieren de la revisión")
        reference = "cordialidad_forward" if direction == "ida" else "cordialidad_reverse"
        metrics = self.estimate([self.lengths[e] for e in edges], total,
                                *self.speeds[reference], efficiency, price)
        return dict(metrics=metrics, direction=direction,revision=self.revision,review_date=self.day,category="I",
                    origin=pair[0],destination=pair[1],distance_m=path.distance_m,
                    coordinates=coordinates,tolls=tolls,toll_total_cent=total)


def trip_parameters(query):
    params = parse_qs(query, keep_blank_values=True, strict_parsing=True, max_num_fields=4)
    if any(len(v) != 1 for v in params.values()):
        raise ValueError("Parámetro repetido")
    pair = (params.pop("origin", [None])[0], params.pop("destination", [None])[0])
    direction = next((d for d, cities in DIRECTIONS.items() if cities == pair), None)
    if direction is None:
        raise ValueError("Selecciona dos ciudades distintas del corredor")
    if not params:
        return direction, None, None
    if set(params) != {"m_per_l", "cent_per_l"}:
        raise ValueError("Se requieren rendimiento y precio")
    values = []
    for key, low, high in (("m_per_l", 100, 1000000), ("cent_per_l", 1, 10000000)):
        raw = params[key][0]
        if not raw.isascii() or not raw.isdigit() or len(raw) > 8 or not low <= int(raw) <= high:
            raise ValueError("Perfil fuera de rango")
        values.append(int(raw))
    return direction, *values


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--port",type=int,default=8765)
    args=parser.parse_args()
    pilot=Pilot()

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            routes={"/pilot/"+d:d for d in DIRECTIONS}
            key=urlsplit(self.path).path
            status=200
            if key == "/pilot/trip":
                try:
                    arguments = trip_parameters(urlsplit(self.path).query)
                except ValueError as exc:
                    payload, status = {"error": str(exc)}, 400
                else:
                    payload = pilot.route(*arguments)
            elif key in routes:
                payload=pilot.route(routes[key])
            else:
                payload={"error":"Ruta desconocida"}
                status=404
            body=json.dumps(payload,ensure_ascii=False,separators=(",",":")).encode()
            self.send_response(status)
            self.send_header("Content-Type","application/json; charset=utf-8")
            self.send_header("Content-Length",str(len(body)))
            self.end_headers()
            self.wfile.write(body)

    with HTTPServer(("127.0.0.1",args.port),Handler) as server:
        print(f"PERA http://127.0.0.1:{args.port}",flush=True)
        server.serve_forever()


if __name__=="__main__":
    main()
