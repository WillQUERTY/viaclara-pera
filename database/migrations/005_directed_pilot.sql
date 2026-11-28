CREATE TABLE preparation_profile (
 profile_id TEXT PRIMARY KEY,
 definition_json TEXT NOT NULL CHECK(json_valid(definition_json)),
 content_sha256 TEXT NOT NULL CHECK(length(content_sha256)=64)
) STRICT;
CREATE TABLE revision_preparation_profile (
 revision_id TEXT PRIMARY KEY REFERENCES routing_revision ON DELETE RESTRICT,
 profile_id TEXT NOT NULL REFERENCES preparation_profile ON DELETE RESTRICT,
 source_data_timestamp TEXT NOT NULL,
 experimental_only INTEGER NOT NULL CHECK(experimental_only IN(0,1))
) STRICT;
CREATE TABLE revision_osm_edge (
 revision_id TEXT NOT NULL,
 edge_id TEXT NOT NULL,
 osm_way_id TEXT NOT NULL,
 osm_way_version INTEGER NOT NULL CHECK(osm_way_version>0),
 start_index INTEGER NOT NULL CHECK(start_index>=0),
 end_index INTEGER NOT NULL CHECK(end_index>start_index),
 direction INTEGER NOT NULL CHECK(direction IN(-1,1)),
 PRIMARY KEY(revision_id,edge_id),
 FOREIGN KEY(revision_id,edge_id) REFERENCES revision_edge(revision_id,edge_id) ON DELETE RESTRICT
) STRICT;
CREATE TABLE revision_forbidden_path (
 revision_id TEXT NOT NULL REFERENCES routing_revision ON DELETE RESTRICT,
 path_id TEXT NOT NULL,
 source_relation_id TEXT NOT NULL,
 evidence_record_id TEXT NOT NULL REFERENCES source_record ON DELETE RESTRICT,
 PRIMARY KEY(revision_id,path_id)
) STRICT;
CREATE TABLE revision_forbidden_path_step (
 revision_id TEXT NOT NULL,
 path_id TEXT NOT NULL,
 position INTEGER NOT NULL CHECK(position>=0),
 edge_id TEXT NOT NULL,
 PRIMARY KEY(revision_id,path_id,position),
 FOREIGN KEY(revision_id,path_id) REFERENCES revision_forbidden_path(revision_id,path_id) ON DELETE RESTRICT,
 FOREIGN KEY(revision_id,edge_id) REFERENCES revision_edge(revision_id,edge_id) ON DELETE RESTRICT
) STRICT;
CREATE TRIGGER experimental_revision_not_publishable BEFORE UPDATE OF status ON routing_revision
WHEN NEW.status<>'draft' AND EXISTS(SELECT 1 FROM revision_preparation_profile
 WHERE revision_id=NEW.revision_id AND experimental_only=1)
BEGIN SELECT RAISE(ABORT,'Experimental revision must remain draft'); END;
CREATE TRIGGER preparation_profile_no_update BEFORE UPDATE ON preparation_profile
BEGIN SELECT RAISE(ABORT,'Profile definition is immutable'); END;
CREATE TRIGGER preparation_profile_no_delete BEFORE DELETE ON preparation_profile
BEGIN SELECT RAISE(ABORT,'Profile definition is immutable'); END;
CREATE TRIGGER draft_revision_preparation_profile_insert BEFORE INSERT ON revision_preparation_profile
 WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft'
 BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
 CREATE TRIGGER invalidate_revision_preparation_profile_insert AFTER INSERT ON revision_preparation_profile BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN(NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Preparation profile or restrictions changed'
 WHERE revision_id IN(NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_preparation_profile_update BEFORE UPDATE ON revision_preparation_profile
 WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' OR coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft'
 BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
 CREATE TRIGGER invalidate_revision_preparation_profile_update AFTER UPDATE ON revision_preparation_profile BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN(OLD.revision_id,NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Preparation profile or restrictions changed'
 WHERE revision_id IN(OLD.revision_id,NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_preparation_profile_delete BEFORE DELETE ON revision_preparation_profile
 WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft'
 BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
 CREATE TRIGGER invalidate_revision_preparation_profile_delete AFTER DELETE ON revision_preparation_profile BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN(OLD.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Preparation profile or restrictions changed'
 WHERE revision_id IN(OLD.revision_id);
 END;
CREATE TRIGGER draft_revision_osm_edge_insert BEFORE INSERT ON revision_osm_edge
 WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft'
 BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
 CREATE TRIGGER invalidate_revision_osm_edge_insert AFTER INSERT ON revision_osm_edge BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN(NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Preparation profile or restrictions changed'
 WHERE revision_id IN(NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_osm_edge_update BEFORE UPDATE ON revision_osm_edge
 WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' OR coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft'
 BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
 CREATE TRIGGER invalidate_revision_osm_edge_update AFTER UPDATE ON revision_osm_edge BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN(OLD.revision_id,NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Preparation profile or restrictions changed'
 WHERE revision_id IN(OLD.revision_id,NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_osm_edge_delete BEFORE DELETE ON revision_osm_edge
 WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft'
 BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
 CREATE TRIGGER invalidate_revision_osm_edge_delete AFTER DELETE ON revision_osm_edge BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN(OLD.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Preparation profile or restrictions changed'
 WHERE revision_id IN(OLD.revision_id);
 END;
CREATE TRIGGER draft_revision_forbidden_path_insert BEFORE INSERT ON revision_forbidden_path
 WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft'
 BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
 CREATE TRIGGER invalidate_revision_forbidden_path_insert AFTER INSERT ON revision_forbidden_path BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN(NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Preparation profile or restrictions changed'
 WHERE revision_id IN(NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_forbidden_path_update BEFORE UPDATE ON revision_forbidden_path
 WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' OR coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft'
 BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
 CREATE TRIGGER invalidate_revision_forbidden_path_update AFTER UPDATE ON revision_forbidden_path BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN(OLD.revision_id,NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Preparation profile or restrictions changed'
 WHERE revision_id IN(OLD.revision_id,NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_forbidden_path_delete BEFORE DELETE ON revision_forbidden_path
 WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft'
 BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
 CREATE TRIGGER invalidate_revision_forbidden_path_delete AFTER DELETE ON revision_forbidden_path BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN(OLD.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Preparation profile or restrictions changed'
 WHERE revision_id IN(OLD.revision_id);
 END;
CREATE TRIGGER draft_revision_forbidden_path_step_insert BEFORE INSERT ON revision_forbidden_path_step
 WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft'
 BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
 CREATE TRIGGER invalidate_revision_forbidden_path_step_insert AFTER INSERT ON revision_forbidden_path_step BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN(NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Preparation profile or restrictions changed'
 WHERE revision_id IN(NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_forbidden_path_step_update BEFORE UPDATE ON revision_forbidden_path_step
 WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft' OR coalesce((SELECT status FROM routing_revision WHERE revision_id=NEW.revision_id),'missing')<>'draft'
 BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
 CREATE TRIGGER invalidate_revision_forbidden_path_step_update AFTER UPDATE ON revision_forbidden_path_step BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN(OLD.revision_id,NEW.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Preparation profile or restrictions changed'
 WHERE revision_id IN(OLD.revision_id,NEW.revision_id);
 END;
CREATE TRIGGER draft_revision_forbidden_path_step_delete BEFORE DELETE ON revision_forbidden_path_step
 WHEN coalesce((SELECT status FROM routing_revision WHERE revision_id=OLD.revision_id),'missing')<>'draft'
 BEGIN SELECT RAISE(ABORT,'Only draft revision may change'); END;
 CREATE TRIGGER invalidate_revision_forbidden_path_step_delete AFTER DELETE ON revision_forbidden_path_step BEGIN
 UPDATE routing_revision SET content_sha256=NULL WHERE revision_id IN(OLD.revision_id);
 UPDATE revision_check SET outcome='pending',report_document_id=NULL,details='Preparation profile or restrictions changed'
 WHERE revision_id IN(OLD.revision_id);
 END;
