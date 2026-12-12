CREATE TABLE IF NOT EXISTS worlds (
 id TEXT PRIMARY KEY NOT NULL, active INTEGER NOT NULL, tick INTEGER NOT NULL CHECK(tick BETWEEN 0 AND 2000),
 FOREIGN KEY(id,active,tick) REFERENCES generations(id,g,tick) DEFERRABLE INITIALLY DEFERRED
) STRICT;
CREATE TABLE IF NOT EXISTS generations (
 id TEXT NOT NULL, g INTEGER NOT NULL CHECK(g>0), tick INTEGER NOT NULL CHECK(tick BETWEEN 0 AND 2000),
 kind TEXT NOT NULL CHECK(kind IN ('manual','auto','recovery','migration','fork')),
 size INTEGER NOT NULL CHECK(size BETWEEN 1 AND 536870912),
 h_save TEXT NOT NULL CHECK(length(h_save)=64), h_file TEXT NOT NULL CHECK(length(h_file)=64),
 hashes TEXT NOT NULL CHECK(json_valid(hashes)), commands TEXT NOT NULL CHECK(json_valid(commands)),
 events TEXT NOT NULL CHECK(json_valid(events)), mods TEXT NOT NULL CHECK(json_valid(mods)),
 seed TEXT NOT NULL, parent TEXT, completeness TEXT NOT NULL CHECK(completeness IN ('COMPLETE','MISSING_IN_V1')),
 PRIMARY KEY(id,g), UNIQUE(id,g,tick), FOREIGN KEY(id) REFERENCES worlds(id) DEFERRABLE INITIALLY DEFERRED
) STRICT;
CREATE TABLE IF NOT EXISTS history (
 id TEXT NOT NULL REFERENCES worlds(id) DEFERRABLE INITIALLY DEFERRED,
 q INTEGER NOT NULL CHECK(q>=0),season INTEGER NOT NULL CHECK(season=q%4),
 population INTEGER NOT NULL CHECK(population>=0), grain_g INTEGER NOT NULL CHECK(grain_g>=0),
 h_snapshot TEXT NOT NULL CHECK(length(h_snapshot)=64),
 h_row TEXT NOT NULL CHECK(length(h_row)=64),PRIMARY KEY (id,q)
) STRICT;
CREATE TABLE IF NOT EXISTS retired (
 id TEXT NOT NULL,g INTEGER NOT NULL, PRIMARY KEY(id,g), FOREIGN KEY(id,g) REFERENCES generations(id,g)
) STRICT;
CREATE TRIGGER IF NOT EXISTS forward_only BEFORE UPDATE ON worlds
 WHEN NEW.active<=OLD.active OR NEW.tick<OLD.tick OR NEW.id<>OLD.id
 BEGIN SELECT RAISE(ABORT,'use a new world to recover'); END;
CREATE TRIGGER IF NOT EXISTS immutable_generation BEFORE UPDATE ON generations
 BEGIN SELECT RAISE(ABORT,'immutable generation'); END;
CREATE TRIGGER IF NOT EXISTS never_retire_active BEFORE INSERT ON retired
 WHEN EXISTS(SELECT 1 FROM worlds WHERE id=NEW.id AND active=NEW.g)
 BEGIN SELECT RAISE(ABORT,'active generation'); END;
PRAGMA user_version=2;
