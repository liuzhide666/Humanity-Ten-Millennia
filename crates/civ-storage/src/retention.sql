-- SAVE V2 logical file encoding is unchanged. Older writers reject index revision 3.
CREATE TABLE pinned_refs (
 id TEXT NOT NULL,g INTEGER NOT NULL,label TEXT NOT NULL CHECK(length(label) BETWEEN 1 AND 128),
 PRIMARY KEY(id,g,label), FOREIGN KEY(id,g) REFERENCES generations(id,g)
) STRICT;
CREATE TABLE retention_audit(
 seq INTEGER PRIMARY KEY,id TEXT NOT NULL,g INTEGER NOT NULL,event TEXT NOT NULL,
 detail TEXT NOT NULL, at_utc TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
 FOREIGN KEY(id,g) REFERENCES generations(id,g)
) STRICT;
CREATE TRIGGER protect_retirement BEFORE INSERT ON retired WHEN
 NOT EXISTS(SELECT 1 FROM generations WHERE id=NEW.id AND g=NEW.g AND kind='auto' AND tick%400<>0)
 OR EXISTS(SELECT 1 FROM pinned_refs WHERE id=NEW.id AND g=NEW.g)
 BEGIN SELECT RAISE(ABORT,'protected generation'); END;
CREATE TRIGGER reject_late_pin BEFORE INSERT ON pinned_refs WHEN
 EXISTS(SELECT 1 FROM retired WHERE id=NEW.id AND g=NEW.g)
 BEGIN SELECT RAISE(ABORT,'generation retired'); END;
CREATE TRIGGER fixed_reference BEFORE UPDATE ON pinned_refs
 BEGIN SELECT RAISE(ABORT,'immutable reference'); END;
CREATE TRIGGER no_implicit_unpin BEFORE DELETE ON pinned_refs
 BEGIN SELECT RAISE(ABORT,'release not supported'); END;
PRAGMA user_version=3;
