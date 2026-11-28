-- Append corrections; never rewrite what a source or a past review said.
CREATE TRIGGER assignment_lineage BEFORE INSERT ON station_identifier_assignment BEGIN
 SELECT RAISE(ABORT,'Identifier correction must supersede current assignment')
 WHERE EXISTS(SELECT 1 FROM station_identifier_assignment a WHERE a.namespace_id=NEW.namespace_id
 AND a.external_key=NEW.external_key AND NOT EXISTS(SELECT 1 FROM station_identifier_assignment n WHERE n.supersedes_id=a.assignment_id))
 AND NEW.supersedes_id IS NULL;
 SELECT RAISE(ABORT,'Identifier lineage must keep namespace and key')
 WHERE NEW.supersedes_id IS NOT NULL AND NOT EXISTS(
 SELECT 1 FROM station_identifier_assignment a WHERE a.assignment_id=NEW.supersedes_id
 AND a.namespace_id=NEW.namespace_id AND a.external_key=NEW.external_key);
END;
CREATE TRIGGER tariff_lineage BEFORE INSERT ON tariff_reference BEGIN
 SELECT RAISE(ABORT,'Accepted tariff needs approved review')
 WHERE NOT EXISTS(SELECT 1 FROM review WHERE review_id=NEW.review_id AND verdict='approved');
 SELECT RAISE(ABORT,'Tariff correction must keep station and category')
 WHERE NEW.supersedes_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM tariff_reference t
 WHERE t.reference_id=NEW.supersedes_id AND t.station_id=NEW.station_id AND t.category_id=NEW.category_id);
 SELECT RAISE(ABORT,'Overlapping current tariff scope')
 WHERE EXISTS(SELECT 1 FROM tariff_reference t WHERE t.station_id=NEW.station_id AND t.category_id=NEW.category_id
 AND (NEW.supersedes_id IS NULL OR t.reference_id<>NEW.supersedes_id)
 AND NOT EXISTS(SELECT 1 FROM tariff_reference n WHERE n.supersedes_id=t.reference_id)
 AND coalesce(t.reviewed_for_date,t.effective_from) <
     coalesce(CASE WHEN NEW.scope_kind='review_date' THEN date(NEW.reviewed_for_date,'+1 day') ELSE NEW.effective_to_exclusive END,'9999-12-31')
 AND coalesce(NEW.reviewed_for_date,NEW.effective_from) <
     coalesce(CASE WHEN t.scope_kind='review_date' THEN date(t.reviewed_for_date,'+1 day') ELSE t.effective_to_exclusive END,'9999-12-31'));
END;
CREATE TRIGGER issue_lineage BEFORE INSERT ON quality_issue_event BEGIN
 SELECT RAISE(ABORT,'Issue event must supersede previous event')
 WHERE NEW.supersedes_event_id IS NULL AND EXISTS(SELECT 1 FROM quality_issue_event WHERE issue_id=NEW.issue_id);
 SELECT RAISE(ABORT,'Resolution needs approved review')
 WHERE NEW.state='resolved' AND NOT EXISTS(SELECT 1 FROM review WHERE review_id=NEW.review_id AND verdict='approved');
END;
CREATE TRIGGER fuel_reference_review BEFORE INSERT ON fuel_price_reference BEGIN
 SELECT RAISE(ABORT,'Fuel reference needs approved review')
 WHERE NOT EXISTS(SELECT 1 FROM review WHERE review_id=NEW.review_id AND verdict='approved');
 SELECT RAISE(ABORT,'Unknown gallon cannot become a normalized price')
 WHERE EXISTS(SELECT 1 FROM fuel_price_observation WHERE observation_id=NEW.observation_id AND quoted_unit IN ('UNKNOWN','UNSPECIFIED_GAL'));
END;
CREATE TRIGGER revision_initial_status BEFORE INSERT ON routing_revision
WHEN NEW.status<>'draft' BEGIN SELECT RAISE(ABORT,'New revision must be draft'); END;
CREATE TRIGGER revision_stable_identity BEFORE UPDATE OF revision_id,dataset_id ON routing_revision
WHEN NEW.revision_id<>OLD.revision_id OR NEW.dataset_id<>OLD.dataset_id
BEGIN SELECT RAISE(ABORT,'Revision identity is permanent'); END;
CREATE TRIGGER revision_metadata_invalidates AFTER UPDATE OF contract_version,scope_description,reviewed_for_date,parent_revision_id ON routing_revision
WHEN OLD.status='draft' AND (NEW.contract_version IS NOT OLD.contract_version
 OR NEW.scope_description IS NOT OLD.scope_description OR NEW.reviewed_for_date IS NOT OLD.reviewed_for_date
 OR NEW.parent_revision_id IS NOT OLD.parent_revision_id)
BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id=NEW.revision_id;
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Revision scope changed; validation required'
 WHERE revision_id=NEW.revision_id;
END;
CREATE TRIGGER revision_immutable BEFORE UPDATE ON routing_revision
WHEN OLD.status<>'draft' AND NOT(
 OLD.status='validated' AND NEW.status='published'
 AND NEW.revision_id IS OLD.revision_id AND NEW.dataset_id IS OLD.dataset_id
 AND NEW.parent_revision_id IS OLD.parent_revision_id AND NEW.contract_version IS OLD.contract_version
 AND NEW.scope_description IS OLD.scope_description AND NEW.reviewed_for_date IS OLD.reviewed_for_date
 AND NEW.content_sha256 IS OLD.content_sha256 AND NEW.created_at IS OLD.created_at)
BEGIN SELECT RAISE(ABORT,'Validated snapshot is immutable'); END;
CREATE TRIGGER revision_no_delete BEFORE DELETE ON routing_revision
WHEN OLD.status<>'draft' BEGIN SELECT RAISE(ABORT,'Validated snapshot is immutable'); END;
CREATE TRIGGER revision_validate BEFORE UPDATE OF status ON routing_revision
WHEN NEW.status<>OLD.status BEGIN
 SELECT RAISE(ABORT,'Invalid revision transition')
 WHERE NOT(OLD.status='draft' AND NEW.status='validated' OR OLD.status='validated' AND NEW.status='published');
 SELECT RAISE(ABORT,'Revision requires content hash and all checks')
 WHERE NEW.content_sha256 IS NULL OR NEW.reviewed_for_date IS NULL OR EXISTS(
 SELECT 1 FROM required_revision_check q WHERE NOT EXISTS(SELECT 1 FROM revision_check c
 WHERE c.revision_id=NEW.revision_id AND c.check_code=q.check_code AND c.outcome='passed'));
 SELECT RAISE(ABORT,'Revision requires active edges and reviewed city anchors')
 WHERE NOT EXISTS(SELECT 1 FROM revision_edge WHERE revision_id=NEW.revision_id AND active=1)
 OR (SELECT count(*) FROM revision_city WHERE revision_id=NEW.revision_id)<2
 OR EXISTS(SELECT 1 FROM revision_city c JOIN review v USING(review_id)
 WHERE c.revision_id=NEW.revision_id AND v.verdict<>'approved');
 SELECT RAISE(ABORT,'Active edge needs distance, coverage and enabled endpoints')
 WHERE EXISTS(SELECT 1 FROM revision_edge e
 JOIN revision_node a ON a.revision_id=e.revision_id AND a.node_id=e.from_node_id
 JOIN revision_node b ON b.revision_id=e.revision_id AND b.node_id=e.to_node_id
 WHERE e.revision_id=NEW.revision_id AND e.active=1 AND
 (e.distance_m IS NULL OR e.toll_coverage<>'verified' OR a.active=0 OR b.active=0));
 SELECT RAISE(ABORT,'Selected tariff or rule lacks approved evidence')
 WHERE EXISTS(SELECT 1 FROM revision_tariff_reference b JOIN tariff_reference t USING(reference_id)
 WHERE b.revision_id=NEW.revision_id AND NOT EXISTS(SELECT 1 FROM tariff_reference_evidence WHERE reference_id=t.reference_id))
 OR EXISTS(SELECT 1 FROM revision_toll_rule b JOIN toll_rule t USING(rule_id) JOIN review v USING(review_id)
 WHERE b.revision_id=NEW.revision_id AND (v.verdict<>'approved' OR NOT EXISTS(SELECT 1 FROM toll_rule_evidence WHERE rule_id=t.rule_id)));
 SELECT RAISE(ABORT,'Selected tariff does not cover snapshot date')
 WHERE EXISTS(SELECT 1 FROM revision_tariff_reference b JOIN tariff_reference t USING(reference_id)
 WHERE b.revision_id=NEW.revision_id AND NOT(
 (t.scope_kind='review_date' AND t.reviewed_for_date=NEW.reviewed_for_date)
 OR (t.scope_kind='effective_interval' AND t.effective_from<=NEW.reviewed_for_date
 AND (t.effective_to_exclusive IS NULL OR NEW.reviewed_for_date<t.effective_to_exclusive))));
END;
CREATE TRIGGER dataset_active_insert BEFORE INSERT ON routing_dataset
 WHEN NEW.active_revision_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM routing_revision
 WHERE revision_id=NEW.active_revision_id AND dataset_id=NEW.dataset_id AND status='published')
 BEGIN SELECT RAISE(ABORT,'Active revision must be published in same dataset'); END;
CREATE TRIGGER dataset_active_update BEFORE UPDATE OF active_revision_id ON routing_dataset
 WHEN NEW.active_revision_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM routing_revision
 WHERE revision_id=NEW.active_revision_id AND dataset_id=NEW.dataset_id AND status='published')
 BEGIN SELECT RAISE(ABORT,'Active revision must be published in same dataset'); END;
CREATE TRIGGER immutable_source_dataset_update BEFORE UPDATE ON source_dataset BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_source_dataset_delete BEFORE DELETE ON source_dataset BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_publisher_update BEFORE UPDATE ON publisher BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_publisher_delete BEFORE DELETE ON publisher BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_import_batch_update BEFORE UPDATE ON import_batch BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_import_batch_delete BEFORE DELETE ON import_batch BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_source_document_update BEFORE UPDATE ON source_document BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_source_document_delete BEFORE DELETE ON source_document BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_source_record_update BEFORE UPDATE ON source_record BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_source_record_delete BEFORE DELETE ON source_record BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_review_update BEFORE UPDATE ON review BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_review_delete BEFORE DELETE ON review BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_review_evidence_update BEFORE UPDATE ON review_evidence BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_review_evidence_delete BEFORE DELETE ON review_evidence BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_identifier_namespace_update BEFORE UPDATE ON identifier_namespace BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_identifier_namespace_delete BEFORE DELETE ON identifier_namespace BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_station_identifier_assignment_update BEFORE UPDATE ON station_identifier_assignment BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_station_identifier_assignment_delete BEFORE DELETE ON station_identifier_assignment BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_station_observation_update BEFORE UPDATE ON station_observation BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_station_observation_delete BEFORE DELETE ON station_observation BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_category_scheme_update BEFORE UPDATE ON category_scheme BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_category_scheme_delete BEFORE DELETE ON category_scheme BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_tariff_category_update BEFORE UPDATE ON tariff_category BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_tariff_category_delete BEFORE DELETE ON tariff_category BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_tariff_observation_update BEFORE UPDATE ON tariff_observation BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_tariff_observation_delete BEFORE DELETE ON tariff_observation BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_tariff_reference_update BEFORE UPDATE ON tariff_reference BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_tariff_reference_delete BEFORE DELETE ON tariff_reference BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_tariff_reference_evidence_update BEFORE UPDATE ON tariff_reference_evidence BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_tariff_reference_evidence_delete BEFORE DELETE ON tariff_reference_evidence BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_territorial_coordinate_observation_update BEFORE UPDATE ON territorial_coordinate_observation BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_territorial_coordinate_observation_delete BEFORE DELETE ON territorial_coordinate_observation BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_road_feature_observation_update BEFORE UPDATE ON road_feature_observation BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_road_feature_observation_delete BEFORE DELETE ON road_feature_observation BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_fuel_price_observation_update BEFORE UPDATE ON fuel_price_observation BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_fuel_price_observation_delete BEFORE DELETE ON fuel_price_observation BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_fuel_price_reference_update BEFORE UPDATE ON fuel_price_reference BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_fuel_price_reference_delete BEFORE DELETE ON fuel_price_reference BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_toll_rule_update BEFORE UPDATE ON toll_rule BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_toll_rule_delete BEFORE DELETE ON toll_rule BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_toll_rule_category_update BEFORE UPDATE ON toll_rule_category BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_toll_rule_category_delete BEFORE DELETE ON toll_rule_category BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_toll_rule_evidence_update BEFORE UPDATE ON toll_rule_evidence BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_toll_rule_evidence_delete BEFORE DELETE ON toll_rule_evidence BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_quality_issue_update BEFORE UPDATE ON quality_issue BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_quality_issue_delete BEFORE DELETE ON quality_issue BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_quality_issue_event_update BEFORE UPDATE ON quality_issue_event BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_quality_issue_event_delete BEFORE DELETE ON quality_issue_event BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_quality_issue_record_update BEFORE UPDATE ON quality_issue_record BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_quality_issue_record_delete BEFORE DELETE ON quality_issue_record BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_required_revision_check_update BEFORE UPDATE ON required_revision_check BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_required_revision_check_delete BEFORE DELETE ON required_revision_check BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_graph_node_identity_update BEFORE UPDATE ON graph_node_identity BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_graph_node_identity_delete BEFORE DELETE ON graph_node_identity BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_graph_edge_identity_update BEFORE UPDATE ON graph_edge_identity BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_graph_edge_identity_delete BEFORE DELETE ON graph_edge_identity BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_toll_passage_identity_update BEFORE UPDATE ON toll_passage_identity BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER immutable_toll_passage_identity_delete BEFORE DELETE ON toll_passage_identity BEGIN SELECT RAISE(ABORT,'Append a correction; historical evidence is immutable'); END;
CREATE TRIGGER draft_revision_node_insert BEFORE INSERT ON revision_node WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_node_insert AFTER INSERT ON revision_node BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_node_update BEFORE UPDATE ON revision_node WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' OR coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_node_update AFTER UPDATE ON revision_node BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (OLD.revision_id,NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (OLD.revision_id,NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_node_delete BEFORE DELETE ON revision_node WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_node_delete AFTER DELETE ON revision_node BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (OLD.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (OLD.revision_id);
 END;
CREATE TRIGGER draft_revision_city_insert BEFORE INSERT ON revision_city WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_city_insert AFTER INSERT ON revision_city BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_city_update BEFORE UPDATE ON revision_city WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' OR coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_city_update AFTER UPDATE ON revision_city BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (OLD.revision_id,NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (OLD.revision_id,NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_city_delete BEFORE DELETE ON revision_city WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_city_delete AFTER DELETE ON revision_city BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (OLD.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (OLD.revision_id);
 END;
CREATE TRIGGER draft_revision_station_insert BEFORE INSERT ON revision_station WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_station_insert AFTER INSERT ON revision_station BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_station_update BEFORE UPDATE ON revision_station WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' OR coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_station_update AFTER UPDATE ON revision_station BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (OLD.revision_id,NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (OLD.revision_id,NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_station_delete BEFORE DELETE ON revision_station WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_station_delete AFTER DELETE ON revision_station BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (OLD.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (OLD.revision_id);
 END;
CREATE TRIGGER draft_revision_edge_insert BEFORE INSERT ON revision_edge WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_edge_insert AFTER INSERT ON revision_edge BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_edge_update BEFORE UPDATE ON revision_edge WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' OR coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_edge_update AFTER UPDATE ON revision_edge BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (OLD.revision_id,NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (OLD.revision_id,NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_edge_delete BEFORE DELETE ON revision_edge WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_edge_delete AFTER DELETE ON revision_edge BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (OLD.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (OLD.revision_id);
 END;
CREATE TRIGGER draft_revision_toll_passage_insert BEFORE INSERT ON revision_toll_passage WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_toll_passage_insert AFTER INSERT ON revision_toll_passage BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_toll_passage_update BEFORE UPDATE ON revision_toll_passage WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' OR coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_toll_passage_update AFTER UPDATE ON revision_toll_passage BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (OLD.revision_id,NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (OLD.revision_id,NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_toll_passage_delete BEFORE DELETE ON revision_toll_passage WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_toll_passage_delete AFTER DELETE ON revision_toll_passage BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (OLD.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (OLD.revision_id);
 END;
CREATE TRIGGER draft_revision_tariff_reference_insert BEFORE INSERT ON revision_tariff_reference WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_tariff_reference_insert AFTER INSERT ON revision_tariff_reference BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_tariff_reference_update BEFORE UPDATE ON revision_tariff_reference WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' OR coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_tariff_reference_update AFTER UPDATE ON revision_tariff_reference BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (OLD.revision_id,NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (OLD.revision_id,NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_tariff_reference_delete BEFORE DELETE ON revision_tariff_reference WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_tariff_reference_delete AFTER DELETE ON revision_tariff_reference BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (OLD.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (OLD.revision_id);
 END;
CREATE TRIGGER draft_revision_toll_rule_insert BEFORE INSERT ON revision_toll_rule WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_toll_rule_insert AFTER INSERT ON revision_toll_rule BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_toll_rule_update BEFORE UPDATE ON revision_toll_rule WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' OR coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_toll_rule_update AFTER UPDATE ON revision_toll_rule BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (OLD.revision_id,NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (OLD.revision_id,NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_toll_rule_delete BEFORE DELETE ON revision_toll_rule WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER invalidate_revision_toll_rule_delete AFTER DELETE ON revision_toll_rule BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN (OLD.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Snapshot changed; validation required' WHERE revision_id IN (OLD.revision_id);
 END;
CREATE TRIGGER draft_revision_check_insert BEFORE INSERT ON revision_check WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER draft_revision_check_update BEFORE UPDATE ON revision_check WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' OR coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER draft_revision_check_delete BEFORE DELETE ON revision_check WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
CREATE TRIGGER sealed_tariff_reference_evidence_insert BEFORE INSERT ON tariff_reference_evidence
 WHEN EXISTS(SELECT 1 FROM revision_tariff_reference b JOIN routing_revision r USING(revision_id) WHERE b.reference_id=NEW.reference_id AND r.status<>'draft')
 BEGIN SELECT RAISE(ABORT,'Evidence in validated snapshot is sealed'); END;
CREATE TRIGGER sealed_toll_rule_evidence_insert BEFORE INSERT ON toll_rule_evidence
 WHEN EXISTS(SELECT 1 FROM revision_toll_rule b JOIN routing_revision r USING(revision_id) WHERE b.rule_id=NEW.rule_id AND r.status<>'draft')
 BEGIN SELECT RAISE(ABORT,'Evidence in validated snapshot is sealed'); END;
CREATE TRIGGER sealed_toll_rule_category_insert BEFORE INSERT ON toll_rule_category
 WHEN EXISTS(SELECT 1 FROM revision_toll_rule b JOIN routing_revision r USING(revision_id) WHERE b.rule_id=NEW.rule_id AND r.status<>'draft')
 BEGIN SELECT RAISE(ABORT,'Evidence in validated snapshot is sealed'); END;

