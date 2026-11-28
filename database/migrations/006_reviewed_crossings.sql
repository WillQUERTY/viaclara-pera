-- Evidence for individual crossings of an experimental revision.
CREATE TABLE reviewed_crossing (
    review_id TEXT PRIMARY KEY REFERENCES review,
    revision_id TEXT NOT NULL,
    incoming_edge_id TEXT NOT NULL,
    arrival_node_id TEXT NOT NULL,
    assignment_id TEXT NOT NULL REFERENCES station_identifier_assignment,
    station_id TEXT NOT NULL,
    reference_id TEXT NOT NULL,
    FOREIGN KEY (revision_id,incoming_edge_id) REFERENCES revision_edge(revision_id,edge_id),
    FOREIGN KEY (revision_id,arrival_node_id) REFERENCES revision_node(revision_id,node_id),
    FOREIGN KEY (reference_id,station_id) REFERENCES tariff_reference(reference_id,station_id)
) STRICT;
CREATE TRIGGER reviewed_crossing_consistency BEFORE INSERT ON reviewed_crossing
WHEN NOT EXISTS (
    SELECT 1 FROM revision_edge e JOIN station_identifier_assignment a ON a.assignment_id=NEW.assignment_id
    JOIN review r ON r.review_id=NEW.review_id
    WHERE e.revision_id=NEW.revision_id AND e.edge_id=NEW.incoming_edge_id AND e.to_node_id=NEW.arrival_node_id
    AND a.station_id=NEW.station_id AND a.review_id=r.review_id AND r.verdict='approved'
)
BEGIN SELECT RAISE(ABORT,'Inconsistent crossing evidence'); END;
CREATE TRIGGER reviewed_crossing_no_update BEFORE UPDATE ON reviewed_crossing
BEGIN SELECT RAISE(ABORT,'Historical crossing review is immutable'); END;
CREATE TRIGGER reviewed_crossing_no_delete BEFORE DELETE ON reviewed_crossing
BEGIN SELECT RAISE(ABORT,'Historical crossing review is immutable'); END;
