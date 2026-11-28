-- Identity approval is derived from current reviewed assignments, not a frozen flag.
-- Initial identity_state values are fully represented by their assignment reviews.
ALTER TABLE toll_station DROP COLUMN identity_state;
CREATE VIEW current_toll_station_identity AS
 SELECT s.*, CASE WHEN EXISTS(
   SELECT 1 FROM current_station_identifier a WHERE a.station_id=s.station_id
 ) THEN 'identified' ELSE 'candidate' END AS identity_state
 FROM toll_station s;

-- SQLite CHECK accepts NULL; a suspension must explicitly state a zero override.
CREATE TRIGGER suspension_requires_explicit_zero BEFORE INSERT ON toll_rule
WHEN NEW.rule_kind='date_suspension' AND NEW.amount_override_cop_cent IS NOT 0
BEGIN SELECT RAISE(ABORT,'Suspension requires explicit zero amount'); END;

CREATE TRIGGER capital_requires_approved_review BEFORE INSERT ON department_capital
WHEN NOT EXISTS(SELECT 1 FROM review WHERE review_id=NEW.review_id AND verdict='approved')
BEGIN SELECT RAISE(ABORT,'Capital relationship requires approved review'); END;
