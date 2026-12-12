"""Recompute committed accounts and verify byte-exact INT-01 JSONL exports."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil

SIGNED_64 = (1 << 63) - 1
SIGNED_128 = (1 << 127) - 1
ENCODING = "HTM-DECIMAL-I64-I128-V1"
BASELINE = "862b508dbc5c7dbf1580236db902719549d81d22fa017e72ee7462fa8cdeb4bb"


def count(value, limit=SIGNED_64):
    if type(value) is not str:
        raise ValueError(f"integer account did not cross the boundary as a string: {value!r}")
    number = int(value)
    if number < 0 or number > limit or str(number) != value:
        raise ValueError(f"invalid exact nonnegative account: {value}")
    return number


def check(proof_file, retain):
    proof = json.loads(proof_file.read_bytes())
    require(proof["failures"] == [], "native proof reported a failure")
    pages = sorted(Path(proof["journal_folder"]).glob("*.json"))
    exported = Path(proof["journal_path"])
    receipts = []
    quarter = moved = 0
    with exported.open("rb") as stream:
        header = json.loads(stream.readline())
        require(header["layout"] == "NATIVE_JOURNAL_PAGES_JSONL_V1", "unexpected export layout")
        require(header["integer_encoding"] == ENCODING, "unexpected export integer identity")
        for file in pages:
            raw = file.read_bytes()
            require(stream.readline().rstrip(b"\r\n") == raw, f"export changed page {file.name}")
            page = json.loads(raw)["data"]
            require(page["integer_encoding"] == ENCODING, "unexpected page integer identity")
            for event in page["events"]:
                receipts.append(event["receipt"]["status"])
            for row in page["quarters"]:
                require(row["quarter"] == quarter, "journal gap or duplicate")
                quarter += 1
                a = {k: count(v, SIGNED_128 if k.startswith("market_") or k == "traded_g" else SIGNED_64)
                     for k, v in row["ledgers"].items()}
                require(a["pop_before"] + a["births"] - a["deaths"] == a["pop_after"], "population ledger")
                require(a["grain_before_g"] + a["produced_g"] - a["consumed_g"] - a["spoiled_g"] ==
                        a["grain_after_g"], "grain ledger")
                require(count(row["row"]["total_grain_g"]) == a["grain_after_g"], "grain view diverged")
                require(count(row["row"]["total_pop"]) == a["pop_after"], "population view diverged")
                routes = row["observations"]["migrations"]
                require(sum(r["people"] for r in routes) == a["migrations"], "migration totals")
                require(all(r["from_id"] != r["to_id"] and r["people"] == 1 for r in routes), "migration endpoints")
                moved += a["migrations"]
            require((quarter, len(receipts)) == (page["next_quarter"], page["next_event"]), "journal cursor mismatch")
        require(not stream.read(1), "additional bytes after last journal page")
    require(quarter == header["received_quarters"] == proof["quarters_received"], "missing quarter")
    require(len(receipts) == header["receipts"], "missing receipt")
    expected = [] if proof["scenario"] == "baseline" else ["QUEUED", "APPLIED", "CANCELLED"]
    require(receipts == expected, "policy receipt order")
    if proof["scenario"] == "baseline" and quarter == 2000:
        require(proof["audit"]["hashes"]["H_snapshot"] == BASELINE, "frozen no-policy hash")
    if retain:
        shutil.copyfile(exported, proof_file.with_name(proof_file.stem + "-journal.jsonl"))
    return {"quarters": quarter, "migration_people": moved, "receipts": receipts,
            "scenario": proof["scenario"], "renderer": proof["renderer"], "audit": proof["audit"],
            "export_sha256": hashlib.sha256(exported.read_bytes()).hexdigest()}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("proof", nargs="+", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--retain-export", action="store_true")
    args = parser.parse_args()
    profiles = {str(f): check(f, args.retain_export) for f in args.proof}
    intervention = [data for data in profiles.values() if data["scenario"] != "baseline"]
    require(len({json.dumps(data["audit"], sort_keys=True) for data in intervention}) <= 1,
            "different science or RNG state under the same player command")
    text = json.dumps(profiles, indent=2) + "\n"
    args.out.write_text(text)
    print(text, end="")


if __name__ == "__main__":
    main()
