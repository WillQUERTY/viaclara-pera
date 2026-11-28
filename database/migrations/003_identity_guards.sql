CREATE TRIGGER immutable_toll_station_update BEFORE UPDATE ON toll_station BEGIN SELECT RAISE(ABORT,'Canonical identity is permanent; record correction explicitly'); END;
CREATE TRIGGER immutable_toll_station_delete BEFORE DELETE ON toll_station BEGIN SELECT RAISE(ABORT,'Canonical identity is permanent; record correction explicitly'); END;
CREATE TRIGGER immutable_administrative_area_update BEFORE UPDATE ON administrative_area BEGIN SELECT RAISE(ABORT,'Canonical identity is permanent; record correction explicitly'); END;
CREATE TRIGGER immutable_administrative_area_delete BEFORE DELETE ON administrative_area BEGIN SELECT RAISE(ABORT,'Canonical identity is permanent; record correction explicitly'); END;
CREATE TRIGGER immutable_territorial_unit_update BEFORE UPDATE ON territorial_unit BEGIN SELECT RAISE(ABORT,'Canonical identity is permanent; record correction explicitly'); END;
CREATE TRIGGER immutable_territorial_unit_delete BEFORE DELETE ON territorial_unit BEGIN SELECT RAISE(ABORT,'Canonical identity is permanent; record correction explicitly'); END;
CREATE TRIGGER immutable_city_update BEFORE UPDATE ON city BEGIN SELECT RAISE(ABORT,'Canonical identity is permanent; record correction explicitly'); END;
CREATE TRIGGER immutable_city_delete BEFORE DELETE ON city BEGIN SELECT RAISE(ABORT,'Canonical identity is permanent; record correction explicitly'); END;
CREATE TRIGGER immutable_department_capital_update BEFORE UPDATE ON department_capital BEGIN SELECT RAISE(ABORT,'Canonical identity is permanent; record correction explicitly'); END;
CREATE TRIGGER immutable_department_capital_delete BEFORE DELETE ON department_capital BEGIN SELECT RAISE(ABORT,'Canonical identity is permanent; record correction explicitly'); END;
CREATE TRIGGER immutable_road_corridor_update BEFORE UPDATE ON road_corridor BEGIN SELECT RAISE(ABORT,'Canonical identity is permanent; record correction explicitly'); END;
CREATE TRIGGER immutable_road_corridor_delete BEFORE DELETE ON road_corridor BEGIN SELECT RAISE(ABORT,'Canonical identity is permanent; record correction explicitly'); END;
CREATE TRIGGER immutable_fuel_type_update BEFORE UPDATE ON fuel_type BEGIN SELECT RAISE(ABORT,'Canonical identity is permanent; record correction explicitly'); END;
CREATE TRIGGER immutable_fuel_type_delete BEFORE DELETE ON fuel_type BEGIN SELECT RAISE(ABORT,'Canonical identity is permanent; record correction explicitly'); END;
CREATE TRIGGER invalidate_evidence_tariff_reference_evidence AFTER INSERT ON tariff_reference_evidence BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE status='draft' AND revision_id IN(SELECT revision_id FROM revision_tariff_reference WHERE reference_id=NEW.reference_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Selected reference evidence changed; validation required'
 WHERE revision_id IN(SELECT revision_id FROM revision_tariff_reference WHERE reference_id=NEW.reference_id);
END;
CREATE TRIGGER invalidate_evidence_toll_rule_evidence AFTER INSERT ON toll_rule_evidence BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE status='draft' AND revision_id IN(SELECT revision_id FROM revision_toll_rule WHERE rule_id=NEW.rule_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Selected reference evidence changed; validation required'
 WHERE revision_id IN(SELECT revision_id FROM revision_toll_rule WHERE rule_id=NEW.rule_id);
END;
CREATE TRIGGER invalidate_evidence_toll_rule_category AFTER INSERT ON toll_rule_category BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE status='draft' AND revision_id IN(SELECT revision_id FROM revision_toll_rule WHERE rule_id=NEW.rule_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Selected reference evidence changed; validation required'
 WHERE revision_id IN(SELECT revision_id FROM revision_toll_rule WHERE rule_id=NEW.rule_id);
END;
