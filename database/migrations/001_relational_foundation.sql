-- Immutable observations and reviewed references are distinct from graph snapshots.
CREATE TABLE publisher (
    publisher_id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    homepage TEXT
) STRICT;

CREATE TABLE source_dataset (
    source_id TEXT PRIMARY KEY,
    publisher_id TEXT NOT NULL REFERENCES publisher ON DELETE RESTRICT,
    name TEXT NOT NULL,
    canonical_url TEXT NOT NULL,
    external_resource_id TEXT,
    license_label TEXT,
    UNIQUE(publisher_id, canonical_url)
) STRICT;

CREATE TABLE import_batch (
    batch_id TEXT PRIMARY KEY,
    input_sha256 TEXT NOT NULL CHECK(length(input_sha256)=64 AND input_sha256 NOT GLOB '*[^0-9a-f]*'),
    importer_version TEXT NOT NULL,
    recorded_at TEXT NOT NULL,
    UNIQUE(input_sha256, importer_version)
) STRICT;

CREATE TABLE source_document (
    document_id TEXT PRIMARY KEY,
    source_id TEXT NOT NULL REFERENCES source_dataset ON DELETE RESTRICT,
    batch_id TEXT NOT NULL REFERENCES import_batch ON DELETE RESTRICT,
    request_url TEXT NOT NULL,
    retrieved_at TEXT,
    local_recorded_at TEXT NOT NULL,
    relative_path TEXT NOT NULL CHECK(relative_path NOT LIKE '/%' AND relative_path NOT LIKE '%\%'),
    content_sha256 TEXT NOT NULL CHECK(length(content_sha256)=64 AND content_sha256 NOT GLOB '*[^0-9a-f]*'),
    byte_length INTEGER NOT NULL CHECK(byte_length>=0),
    media_type TEXT NOT NULL,
    source_updated_at TEXT,
    UNIQUE(relative_path, content_sha256)
) STRICT;
CREATE INDEX document_source_time ON source_document(source_id, retrieved_at);
CREATE INDEX document_hash ON source_document(content_sha256);

CREATE TABLE source_record (
    record_id TEXT PRIMARY KEY,
    document_id TEXT NOT NULL REFERENCES source_document ON DELETE RESTRICT,
    locator TEXT NOT NULL,
    record_kind TEXT NOT NULL,
    extraction_method TEXT NOT NULL CHECK(extraction_method IN ('native','manual_transcription','derived')),
    extractor_version TEXT NOT NULL,
    payload_json TEXT NOT NULL CHECK(json_valid(payload_json)),
    payload_sha256 TEXT NOT NULL CHECK(length(payload_sha256)=64),
    UNIQUE(document_id, locator, extractor_version)
) STRICT;

CREATE TABLE review (
    review_id TEXT PRIMARY KEY,
    verdict TEXT NOT NULL CHECK(verdict IN ('approved','rejected','pending')),
    reviewed_on TEXT NOT NULL CHECK(date(reviewed_on) IS NOT NULL AND date(reviewed_on)=reviewed_on),
    reviewer TEXT NOT NULL,
    reason TEXT NOT NULL,
    report_document_id TEXT REFERENCES source_document ON DELETE RESTRICT
) STRICT;
CREATE TABLE review_evidence (
    review_id TEXT NOT NULL REFERENCES review ON DELETE RESTRICT,
    document_id TEXT NOT NULL REFERENCES source_document ON DELETE RESTRICT,
    locator TEXT NOT NULL,
    PRIMARY KEY(review_id, document_id, locator)
) STRICT;

CREATE TABLE toll_station (
    station_id TEXT PRIMARY KEY,
    display_name TEXT NOT NULL,
    identity_state TEXT NOT NULL CHECK(identity_state IN ('identified','candidate'))
) STRICT;
CREATE TABLE identifier_namespace (
    namespace_id TEXT PRIMARY KEY,
    publisher_id TEXT NOT NULL REFERENCES publisher ON DELETE RESTRICT,
    description TEXT NOT NULL
) STRICT;
CREATE TABLE station_identifier_assignment (
    assignment_id TEXT PRIMARY KEY,
    namespace_id TEXT NOT NULL REFERENCES identifier_namespace ON DELETE RESTRICT,
    external_key TEXT NOT NULL CHECK(length(trim(external_key))>0),
    station_id TEXT NOT NULL REFERENCES toll_station ON DELETE RESTRICT,
    review_id TEXT NOT NULL REFERENCES review ON DELETE RESTRICT,
    supersedes_id TEXT UNIQUE REFERENCES station_identifier_assignment ON DELETE RESTRICT,
    CHECK(supersedes_id IS NULL OR supersedes_id<>assignment_id),
    UNIQUE(assignment_id, namespace_id, external_key)
) STRICT;
CREATE INDEX identifier_key ON station_identifier_assignment(namespace_id, external_key);

CREATE TABLE station_observation (
    observation_id TEXT PRIMARY KEY,
    record_id TEXT NOT NULL UNIQUE REFERENCES source_record ON DELETE RESTRICT,
    namespace_id TEXT NOT NULL REFERENCES identifier_namespace ON DELETE RESTRICT,
    external_key TEXT,
    assignment_id TEXT,
    source_name TEXT NOT NULL,
    longitude REAL,
    latitude REAL,
    geometry_crs INTEGER,
    road_code_text TEXT,
    direction_text TEXT,
    sector_text TEXT,
    CHECK(assignment_id IS NULL OR external_key IS NOT NULL),
    CHECK((longitude IS NULL AND latitude IS NULL) OR
          (longitude IS NOT NULL AND latitude IS NOT NULL AND longitude BETWEEN -180 AND 180 AND latitude BETWEEN -90 AND 90)),
    CHECK(geometry_crs IS NULL OR geometry_crs=4326),
    FOREIGN KEY(assignment_id, namespace_id, external_key)
        REFERENCES station_identifier_assignment(assignment_id, namespace_id, external_key) ON DELETE RESTRICT
) STRICT;
CREATE INDEX station_observation_key ON station_observation(namespace_id, external_key);
CREATE INDEX station_observation_assignment ON station_observation(assignment_id);

CREATE TABLE category_scheme (
    scheme_id TEXT PRIMARY KEY,
    label TEXT NOT NULL,
    description TEXT NOT NULL
) STRICT;
CREATE TABLE tariff_category (
    category_id TEXT PRIMARY KEY,
    scheme_id TEXT NOT NULL REFERENCES category_scheme ON DELETE RESTRICT,
    code TEXT NOT NULL,
    description TEXT NOT NULL,
    UNIQUE(scheme_id, code)
) STRICT;

CREATE TABLE tariff_observation (
    observation_id TEXT PRIMARY KEY,
    record_id TEXT NOT NULL REFERENCES source_record ON DELETE RESTRICT,
    namespace_id TEXT NOT NULL REFERENCES identifier_namespace ON DELETE RESTRICT,
    external_station_key TEXT,
    assignment_id TEXT,
    source_category_code TEXT NOT NULL,
    quoted_amount_text TEXT NOT NULL,
    amount_cop_cent INTEGER CHECK(amount_cop_cent IS NULL OR amount_cop_cent>=0),
    change_date_claim TEXT,
    interpretation_state TEXT NOT NULL CHECK(interpretation_state IN ('parsed_claim','unparsed')),
    CHECK(assignment_id IS NULL OR external_station_key IS NOT NULL),
    UNIQUE(record_id, source_category_code),
    FOREIGN KEY(assignment_id, namespace_id, external_station_key)
        REFERENCES station_identifier_assignment(assignment_id, namespace_id, external_key) ON DELETE RESTRICT
) STRICT;
CREATE INDEX tariff_observation_key ON tariff_observation(namespace_id, external_station_key, source_category_code);

CREATE TABLE tariff_reference (
    reference_id TEXT PRIMARY KEY,
    station_id TEXT NOT NULL REFERENCES toll_station ON DELETE RESTRICT,
    category_id TEXT NOT NULL REFERENCES tariff_category ON DELETE RESTRICT,
    amount_cop_cent INTEGER NOT NULL CHECK(amount_cop_cent>=0),
    scope_kind TEXT NOT NULL CHECK(scope_kind IN ('review_date','effective_interval')),
    reviewed_for_date TEXT,
    effective_from TEXT,
    effective_to_exclusive TEXT,
    review_id TEXT NOT NULL REFERENCES review ON DELETE RESTRICT,
    supersedes_id TEXT UNIQUE REFERENCES tariff_reference ON DELETE RESTRICT,
    CHECK(supersedes_id IS NULL OR supersedes_id<>reference_id),
    UNIQUE(reference_id, station_id),
    CHECK((scope_kind='review_date' AND reviewed_for_date IS NOT NULL AND effective_from IS NULL AND effective_to_exclusive IS NULL)
       OR (scope_kind='effective_interval' AND reviewed_for_date IS NULL AND effective_from IS NOT NULL)),
    CHECK(reviewed_for_date IS NULL OR (date(reviewed_for_date) IS NOT NULL AND date(reviewed_for_date)=reviewed_for_date)),
    CHECK(effective_from IS NULL OR (date(effective_from) IS NOT NULL AND date(effective_from)=effective_from)),
    CHECK(effective_to_exclusive IS NULL OR (date(effective_to_exclusive) IS NOT NULL AND date(effective_to_exclusive)=effective_to_exclusive)),
    CHECK(effective_to_exclusive IS NULL OR effective_from<effective_to_exclusive)
) STRICT;
CREATE INDEX tariff_reference_lookup ON tariff_reference(station_id, category_id, reviewed_for_date, effective_from);
CREATE TABLE tariff_reference_evidence (
    reference_id TEXT NOT NULL REFERENCES tariff_reference ON DELETE RESTRICT,
    record_id TEXT NOT NULL REFERENCES source_record ON DELETE RESTRICT,
    PRIMARY KEY(reference_id, record_id)
) STRICT;

CREATE TABLE administrative_area (
    department_code TEXT PRIMARY KEY CHECK(length(department_code)=2 AND department_code NOT GLOB '*[^0-9]*'),
    name TEXT NOT NULL
) STRICT;
CREATE TABLE territorial_unit (
    divipola_code TEXT PRIMARY KEY CHECK(length(divipola_code)=5 AND divipola_code NOT GLOB '*[^0-9]*'),
    department_code TEXT NOT NULL REFERENCES administrative_area ON DELETE RESTRICT,
    name TEXT NOT NULL,
    source_unit_type TEXT NOT NULL,
    record_id TEXT NOT NULL REFERENCES source_record ON DELETE RESTRICT,
    CHECK(substr(divipola_code,1,2)=department_code)
) STRICT;
CREATE INDEX territory_department ON territorial_unit(department_code);
CREATE TABLE territorial_coordinate_observation (
    observation_id TEXT PRIMARY KEY,
    divipola_code TEXT NOT NULL REFERENCES territorial_unit ON DELETE RESTRICT,
    record_id TEXT NOT NULL UNIQUE REFERENCES source_record ON DELETE RESTRICT,
    longitude REAL NOT NULL CHECK(longitude BETWEEN -180 AND 180),
    latitude REAL NOT NULL CHECK(latitude BETWEEN -90 AND 90),
    geometry_crs INTEGER NOT NULL CHECK(geometry_crs=4326),
    use_label TEXT NOT NULL CHECK(use_label='municipality_reference')
) STRICT;
CREATE TABLE city (
    city_id TEXT PRIMARY KEY,
    territorial_unit_code TEXT NOT NULL REFERENCES territorial_unit ON DELETE RESTRICT,
    display_name TEXT NOT NULL
) STRICT;
CREATE TABLE department_capital (
    department_code TEXT NOT NULL REFERENCES administrative_area ON DELETE RESTRICT,
    city_id TEXT NOT NULL REFERENCES city ON DELETE RESTRICT,
    review_id TEXT NOT NULL REFERENCES review ON DELETE RESTRICT,
    PRIMARY KEY(department_code, city_id)
) STRICT;

CREATE TABLE road_corridor (
    corridor_id TEXT PRIMARY KEY,
    road_code TEXT NOT NULL UNIQUE,
    label TEXT NOT NULL
) STRICT;
CREATE TABLE road_feature_observation (
    observation_id TEXT PRIMARY KEY,
    record_id TEXT NOT NULL UNIQUE REFERENCES source_record ON DELETE RESTRICT,
    corridor_id TEXT REFERENCES road_corridor ON DELETE RESTRICT,
    external_feature_key TEXT NOT NULL,
    road_code_text TEXT,
    route_text TEXT,
    geometry_crs INTEGER NOT NULL CHECK(geometry_crs=4326),
    geometry_json TEXT NOT NULL CHECK(json_valid(geometry_json) AND json_type(geometry_json)='object'),
    declared_all_shapes_length_m REAL CHECK(declared_all_shapes_length_m IS NULL OR declared_all_shapes_length_m>=0),
    source_review_label TEXT
) STRICT;
CREATE INDEX road_observation_corridor ON road_feature_observation(corridor_id);

CREATE TABLE fuel_type (
    fuel_type_id TEXT PRIMARY KEY,
    label TEXT NOT NULL
) STRICT;
CREATE TABLE fuel_price_observation (
    observation_id TEXT PRIMARY KEY,
    record_id TEXT NOT NULL UNIQUE REFERENCES source_record ON DELETE RESTRICT,
    territorial_unit_code TEXT REFERENCES territorial_unit ON DELETE RESTRICT,
    fuel_type_id TEXT REFERENCES fuel_type ON DELETE RESTRICT,
    source_fuel_label TEXT NOT NULL,
    quoted_amount_text TEXT NOT NULL,
    quoted_amount_cop_cent INTEGER CHECK(quoted_amount_cop_cent IS NULL OR quoted_amount_cop_cent>0),
    quoted_unit TEXT NOT NULL CHECK(quoted_unit IN ('L','US_GAL','UNSPECIFIED_GAL','UNKNOWN')),
    source_period_text TEXT,
    normalization_state TEXT NOT NULL CHECK(normalization_state IN ('pending_units','historical','parsed_claim'))
) STRICT;
CREATE TABLE fuel_price_reference (
    reference_id TEXT PRIMARY KEY,
    observation_id TEXT NOT NULL REFERENCES fuel_price_observation ON DELETE RESTRICT,
    amount_cop_cent_per_l INTEGER NOT NULL CHECK(amount_cop_cent_per_l>0),
    conversion_factor_decimal TEXT NOT NULL,
    reviewed_for_date TEXT NOT NULL CHECK(date(reviewed_for_date) IS NOT NULL AND date(reviewed_for_date)=reviewed_for_date),
    review_id TEXT NOT NULL REFERENCES review ON DELETE RESTRICT
) STRICT;

CREATE TABLE toll_rule (
    rule_id TEXT PRIMARY KEY,
    rule_kind TEXT NOT NULL CHECK(rule_kind IN ('date_suspension','prior_payment_window','other')),
    target_station_id TEXT NOT NULL REFERENCES toll_station ON DELETE RESTRICT,
    prerequisite_station_id TEXT REFERENCES toll_station ON DELETE RESTRICT,
    window_s INTEGER CHECK(window_s IS NULL OR window_s>0),
    amount_override_cop_cent INTEGER CHECK(amount_override_cop_cent IS NULL OR amount_override_cop_cent>=0),
    effective_from TEXT,
    effective_to_exclusive TEXT,
    reviewed_for_date TEXT,
    conditions_json TEXT NOT NULL CHECK(json_valid(conditions_json)),
    review_id TEXT NOT NULL REFERENCES review ON DELETE RESTRICT,
    UNIQUE(rule_id, target_station_id),
    CHECK(effective_from IS NULL OR (date(effective_from) IS NOT NULL AND date(effective_from)=effective_from)),
    CHECK(effective_to_exclusive IS NULL OR (date(effective_to_exclusive) IS NOT NULL AND date(effective_to_exclusive)=effective_to_exclusive)),
    CHECK(reviewed_for_date IS NULL OR (date(reviewed_for_date) IS NOT NULL AND date(reviewed_for_date)=reviewed_for_date)),
    CHECK(effective_to_exclusive IS NULL OR (effective_from IS NOT NULL AND effective_from<effective_to_exclusive)),
    CHECK(rule_kind<>'prior_payment_window' OR (prerequisite_station_id IS NOT NULL AND window_s IS NOT NULL)),
    CHECK(rule_kind<>'date_suspension' OR (effective_from IS NOT NULL AND effective_to_exclusive IS NOT NULL AND amount_override_cop_cent=0))
) STRICT;
CREATE TABLE toll_rule_category (
    rule_id TEXT NOT NULL REFERENCES toll_rule ON DELETE RESTRICT,
    category_id TEXT NOT NULL REFERENCES tariff_category ON DELETE RESTRICT,
    PRIMARY KEY(rule_id, category_id)
) STRICT;
CREATE TABLE toll_rule_evidence (
    rule_id TEXT NOT NULL REFERENCES toll_rule ON DELETE RESTRICT,
    record_id TEXT NOT NULL REFERENCES source_record ON DELETE RESTRICT,
    PRIMARY KEY(rule_id, record_id)
) STRICT;

CREATE TABLE quality_issue (
    issue_id TEXT PRIMARY KEY,
    code TEXT NOT NULL,
    station_id TEXT REFERENCES toll_station ON DELETE RESTRICT,
    description TEXT NOT NULL,
    review_id TEXT NOT NULL REFERENCES review ON DELETE RESTRICT
) STRICT;
CREATE INDEX issue_code ON quality_issue(code);
CREATE TABLE quality_issue_event (
    event_id TEXT PRIMARY KEY,
    issue_id TEXT NOT NULL REFERENCES quality_issue ON DELETE RESTRICT,
    state TEXT NOT NULL CHECK(state IN ('open','resolved')),
    review_id TEXT NOT NULL REFERENCES review ON DELETE RESTRICT,
    recorded_at TEXT NOT NULL,
    supersedes_event_id TEXT UNIQUE,
    UNIQUE(event_id, issue_id),
    FOREIGN KEY(supersedes_event_id, issue_id) REFERENCES quality_issue_event(event_id, issue_id) ON DELETE RESTRICT,
    CHECK(supersedes_event_id IS NULL OR supersedes_event_id<>event_id)
) STRICT;
CREATE TABLE quality_issue_record (
    issue_id TEXT NOT NULL REFERENCES quality_issue ON DELETE RESTRICT,
    record_id TEXT NOT NULL REFERENCES source_record ON DELETE RESTRICT,
    PRIMARY KEY(issue_id, record_id)
) STRICT;

CREATE TABLE graph_node_identity (
    node_id TEXT PRIMARY KEY,
    kind TEXT NOT NULL CHECK(kind IN ('junction','city_access','toll_control','other'))
) STRICT;
CREATE TABLE graph_edge_identity (
    edge_id TEXT PRIMARY KEY
) STRICT;
CREATE TABLE toll_passage_identity (
    passage_id TEXT PRIMARY KEY,
    station_id TEXT NOT NULL REFERENCES toll_station ON DELETE RESTRICT,
    movement_label TEXT NOT NULL,
    UNIQUE(passage_id, station_id)
) STRICT;
CREATE TABLE routing_dataset (
    dataset_id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    active_revision_id TEXT,
    FOREIGN KEY(dataset_id, active_revision_id) REFERENCES routing_revision(dataset_id, revision_id) ON DELETE RESTRICT
) STRICT;
CREATE TABLE routing_revision (
    revision_id TEXT PRIMARY KEY,
    dataset_id TEXT NOT NULL REFERENCES routing_dataset ON DELETE RESTRICT,
    parent_revision_id TEXT,
    status TEXT NOT NULL CHECK(status IN ('draft','validated','published')),
    contract_version TEXT NOT NULL,
    scope_description TEXT NOT NULL,
    reviewed_for_date TEXT,
    content_sha256 TEXT CHECK(content_sha256 IS NULL OR (length(content_sha256)=64 AND content_sha256 NOT GLOB '*[^0-9a-f]*')),
    created_at TEXT NOT NULL,
    UNIQUE(dataset_id, revision_id),
    CHECK(reviewed_for_date IS NULL OR (date(reviewed_for_date) IS NOT NULL AND date(reviewed_for_date)=reviewed_for_date)),
    FOREIGN KEY(dataset_id, parent_revision_id) REFERENCES routing_revision(dataset_id, revision_id) ON DELETE RESTRICT,
    CHECK(parent_revision_id IS NULL OR parent_revision_id<>revision_id)
) STRICT;
CREATE INDEX revision_dataset ON routing_revision(dataset_id, status);

CREATE TABLE revision_node (
    revision_id TEXT NOT NULL REFERENCES routing_revision ON DELETE RESTRICT,
    node_id TEXT NOT NULL REFERENCES graph_node_identity ON DELETE RESTRICT,
    longitude REAL NOT NULL CHECK(longitude BETWEEN -180 AND 180),
    latitude REAL NOT NULL CHECK(latitude BETWEEN -90 AND 90),
    active INTEGER NOT NULL CHECK(active IN (0,1)),
    evidence_record_id TEXT NOT NULL REFERENCES source_record ON DELETE RESTRICT,
    PRIMARY KEY(revision_id, node_id)
) STRICT;
CREATE TABLE revision_city (
    revision_id TEXT NOT NULL REFERENCES routing_revision ON DELETE RESTRICT,
    city_id TEXT NOT NULL REFERENCES city ON DELETE RESTRICT,
    node_id TEXT NOT NULL,
    display_name TEXT NOT NULL,
    review_id TEXT NOT NULL REFERENCES review ON DELETE RESTRICT,
    PRIMARY KEY(revision_id, city_id),
    FOREIGN KEY(revision_id, node_id) REFERENCES revision_node(revision_id, node_id) ON DELETE RESTRICT
) STRICT;
CREATE TABLE revision_station (
    revision_id TEXT NOT NULL REFERENCES routing_revision ON DELETE RESTRICT,
    station_id TEXT NOT NULL REFERENCES toll_station ON DELETE RESTRICT,
    display_name TEXT NOT NULL,
    PRIMARY KEY(revision_id, station_id)
) STRICT;
CREATE TABLE revision_edge (
    revision_id TEXT NOT NULL REFERENCES routing_revision ON DELETE RESTRICT,
    edge_id TEXT NOT NULL REFERENCES graph_edge_identity ON DELETE RESTRICT,
    from_node_id TEXT NOT NULL,
    to_node_id TEXT NOT NULL,
    corridor_id TEXT REFERENCES road_corridor ON DELETE RESTRICT,
    distance_m INTEGER CHECK(distance_m IS NULL OR distance_m>0),
    duration_s INTEGER CHECK(duration_s IS NULL OR duration_s>0),
    duration_kind TEXT NOT NULL CHECK(duration_kind IN ('unknown','estimated','observed')),
    active INTEGER NOT NULL CHECK(active IN (0,1)),
    toll_coverage TEXT NOT NULL CHECK(toll_coverage IN ('unknown','partial','verified')),
    geometry_json TEXT CHECK(geometry_json IS NULL OR json_valid(geometry_json)),
    evidence_record_id TEXT NOT NULL REFERENCES source_record ON DELETE RESTRICT,
    PRIMARY KEY(revision_id, edge_id),
    FOREIGN KEY(revision_id, from_node_id) REFERENCES revision_node(revision_id, node_id) ON DELETE RESTRICT,
    FOREIGN KEY(revision_id, to_node_id) REFERENCES revision_node(revision_id, node_id) ON DELETE RESTRICT,
    CHECK((duration_kind='unknown' AND duration_s IS NULL) OR (duration_kind<>'unknown' AND duration_s IS NOT NULL))
) STRICT;
CREATE INDEX edge_origin ON revision_edge(revision_id, from_node_id);
CREATE INDEX edge_destination ON revision_edge(revision_id, to_node_id);
CREATE TABLE revision_toll_passage (
    revision_id TEXT NOT NULL,
    passage_id TEXT NOT NULL REFERENCES toll_passage_identity ON DELETE RESTRICT,
    station_id TEXT NOT NULL,
    edge_id TEXT NOT NULL,
    position INTEGER NOT NULL CHECK(position>=0),
    evidence_record_id TEXT NOT NULL REFERENCES source_record ON DELETE RESTRICT,
    PRIMARY KEY(revision_id, passage_id),
    UNIQUE(revision_id, edge_id, position),
    FOREIGN KEY(revision_id, edge_id) REFERENCES revision_edge(revision_id, edge_id) ON DELETE RESTRICT,
    FOREIGN KEY(passage_id, station_id) REFERENCES toll_passage_identity(passage_id, station_id) ON DELETE RESTRICT,
    FOREIGN KEY(revision_id, station_id) REFERENCES revision_station(revision_id, station_id) ON DELETE RESTRICT
) STRICT;
CREATE TABLE revision_tariff_reference (
    revision_id TEXT NOT NULL REFERENCES routing_revision ON DELETE RESTRICT,
    reference_id TEXT NOT NULL REFERENCES tariff_reference ON DELETE RESTRICT,
    station_id TEXT NOT NULL,
    PRIMARY KEY(revision_id, reference_id),
    FOREIGN KEY(reference_id, station_id) REFERENCES tariff_reference(reference_id, station_id) ON DELETE RESTRICT,
    FOREIGN KEY(revision_id, station_id) REFERENCES revision_station(revision_id, station_id) ON DELETE RESTRICT
) STRICT;
CREATE TABLE revision_toll_rule (
    revision_id TEXT NOT NULL REFERENCES routing_revision ON DELETE RESTRICT,
    rule_id TEXT NOT NULL REFERENCES toll_rule ON DELETE RESTRICT,
    target_station_id TEXT NOT NULL,
    PRIMARY KEY(revision_id, rule_id),
    FOREIGN KEY(rule_id, target_station_id) REFERENCES toll_rule(rule_id, target_station_id) ON DELETE RESTRICT,
    FOREIGN KEY(revision_id, target_station_id) REFERENCES revision_station(revision_id, station_id) ON DELETE RESTRICT
) STRICT;
CREATE TABLE required_revision_check (
    check_code TEXT PRIMARY KEY
) STRICT;
INSERT INTO required_revision_check VALUES
 ('structure'),('directed_topology'),('anchor_scope'),('distance'),
 ('toll_coverage'),('tariff_applicability'),('time_method'),('cost_rule_support'),('engine_snapshot');
CREATE TABLE revision_check (
    revision_id TEXT NOT NULL REFERENCES routing_revision ON DELETE RESTRICT,
    check_code TEXT NOT NULL REFERENCES required_revision_check ON DELETE RESTRICT,
    outcome TEXT NOT NULL CHECK(outcome IN ('pending','passed','failed')),
    validator_version TEXT NOT NULL,
    report_document_id TEXT REFERENCES source_document ON DELETE RESTRICT,
    details TEXT NOT NULL,
    PRIMARY KEY(revision_id, check_code),
    CHECK(outcome<>'passed' OR report_document_id IS NOT NULL)
) STRICT;

CREATE VIEW current_station_identifier AS
 SELECT a.* FROM station_identifier_assignment a JOIN review r USING(review_id)
 WHERE r.verdict='approved' AND NOT EXISTS(
   SELECT 1 FROM station_identifier_assignment newer WHERE newer.supersedes_id=a.assignment_id);
CREATE VIEW current_approved_tariff_reference AS
 SELECT t.*, s.display_name, c.code AS category_code, c.scheme_id
 FROM tariff_reference t JOIN review r USING(review_id)
 JOIN toll_station s USING(station_id) JOIN tariff_category c USING(category_id)
 WHERE r.verdict='approved'
 AND EXISTS(SELECT 1 FROM tariff_reference_evidence e WHERE e.reference_id=t.reference_id)
 AND NOT EXISTS(SELECT 1 FROM tariff_reference newer WHERE newer.supersedes_id=t.reference_id);
CREATE VIEW active_graph_edge AS
 SELECT e.* FROM revision_edge e
 JOIN routing_revision r USING(revision_id)
 JOIN routing_dataset d ON d.dataset_id=r.dataset_id AND d.active_revision_id=r.revision_id
 WHERE r.status='published' AND e.active=1;
CREATE VIEW current_quality_issue AS
 SELECT i.*, e.state, e.recorded_at AS last_event_at
 FROM quality_issue i JOIN quality_issue_event e USING(issue_id)
 WHERE NOT EXISTS(SELECT 1 FROM quality_issue_event newer WHERE newer.supersedes_event_id=e.event_id);
