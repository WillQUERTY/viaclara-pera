-- Operational workspace for interactive CRUD, sessions (empty/loaded), import/export, and query analytics.
-- Keeps forensic evidence tables (001-006) completely untouched.

CREATE TABLE workspace_meta (
    singleton INTEGER PRIMARY KEY CHECK(singleton = 1),
    session_mode TEXT NOT NULL CHECK(session_mode IN ('empty', 'national_default', 'custom')),
    dataset_id TEXT NOT NULL,
    revision_number INTEGER NOT NULL CHECK(revision_number >= 0),
    revision_id TEXT NOT NULL,
    content_sha256 TEXT NOT NULL CHECK(length(content_sha256) = 64),
    updated_at TEXT NOT NULL
) STRICT;

CREATE TABLE workspace_node (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    department TEXT NOT NULL,
    divipola_code TEXT NOT NULL,
    kind TEXT NOT NULL CHECK(kind IN ('city', 'junction', 'toll_control', 'other')),
    lon REAL NOT NULL CHECK(lon BETWEEN -180 AND 180),
    lat REAL NOT NULL CHECK(lat BETWEEN -90 AND 90),
    is_capital INTEGER NOT NULL CHECK(is_capital IN (0, 1)),
    active INTEGER NOT NULL CHECK(active IN (0, 1))
) STRICT;

CREATE TABLE workspace_edge (
    id TEXT PRIMARY KEY,
    from_node TEXT NOT NULL REFERENCES workspace_node(id) ON DELETE RESTRICT,
    to_node TEXT NOT NULL REFERENCES workspace_node(id) ON DELETE RESTRICT,
    name TEXT NOT NULL,
    corridor_code TEXT NOT NULL,
    source TEXT NOT NULL,
    distance_m INTEGER NOT NULL CHECK(distance_m > 0 AND distance_m <= 5000000),
    duration_s INTEGER CHECK(duration_s IS NULL OR (duration_s > 0 AND duration_s <= 50000000)),
    toll_coverage TEXT NOT NULL CHECK(toll_coverage IN ('unknown', 'partial', 'verified')),
    unsupported_cost_rule INTEGER NOT NULL CHECK(unsupported_cost_rule IN (0, 1)),
    unsupported_rule_note TEXT NOT NULL,
    active INTEGER NOT NULL CHECK(active IN (0, 1)),
    geometry_json TEXT CHECK(geometry_json IS NULL OR json_valid(geometry_json))
) STRICT;
CREATE INDEX workspace_edge_from ON workspace_edge(from_node);
CREATE INDEX workspace_edge_to ON workspace_edge(to_node);

CREATE TABLE workspace_edge_toll (
    passage_id TEXT PRIMARY KEY,
    edge_id TEXT NOT NULL REFERENCES workspace_edge(id) ON DELETE CASCADE,
    position INTEGER NOT NULL CHECK(position >= 0),
    station_id TEXT NOT NULL,
    name TEXT NOT NULL,
    department TEXT NOT NULL,
    source TEXT NOT NULL,
    lon REAL CHECK(lon IS NULL OR lon BETWEEN -180 AND 180),
    lat REAL CHECK(lat IS NULL OR lat BETWEEN -90 AND 90),
    tariffs_json TEXT NOT NULL CHECK(json_valid(tariffs_json)),
    active INTEGER NOT NULL CHECK(active IN (0, 1)),
    UNIQUE(edge_id, position)
) STRICT;

CREATE TABLE workspace_forbidden_path (
    path_id TEXT PRIMARY KEY,
    edge_ids_json TEXT NOT NULL CHECK(json_valid(edge_ids_json))
) STRICT;

CREATE TABLE workspace_revision_log (
    log_id INTEGER PRIMARY KEY AUTOINCREMENT,
    revision_number INTEGER NOT NULL,
    revision_id TEXT NOT NULL,
    operation TEXT NOT NULL,
    actor TEXT NOT NULL,
    summary TEXT NOT NULL,
    content_sha256 TEXT NOT NULL,
    created_at TEXT NOT NULL
) STRICT;

CREATE TABLE workspace_import_candidate (
    candidate_id TEXT PRIMARY KEY,
    base_revision INTEGER NOT NULL,
    content_sha256 TEXT NOT NULL,
    payload_json TEXT NOT NULL CHECK(json_valid(payload_json)),
    report_json TEXT NOT NULL CHECK(json_valid(report_json)),
    valid INTEGER NOT NULL CHECK(valid IN (0, 1)),
    created_at TEXT NOT NULL,
    committed_key TEXT UNIQUE
) STRICT;

CREATE TABLE workspace_query_log (
    query_id INTEGER PRIMARY KEY AUTOINCREMENT,
    revision_number INTEGER NOT NULL,
    origin_id TEXT NOT NULL,
    destination_id TEXT NOT NULL,
    vehicle_category TEXT NOT NULL,
    efficiency_m_per_l INTEGER NOT NULL,
    price_cent_per_l INTEGER NOT NULL,
    best_distance_m INTEGER,
    best_duration_s INTEGER,
    best_total_cost_cent INTEGER,
    status TEXT NOT NULL,
    queried_at TEXT NOT NULL
) STRICT;
