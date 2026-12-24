"""Source-only review of migration 009 and T05-A wiring. Run from repository root."""
from hashlib import sha256
from pathlib import Path
import re
import subprocess
import json
active = json.loads(Path("database/baseline-active.json").read_text())

baseline = "b397ac22540b9ee6b824e79c9f6938f6609a919c"
manifest = Path("src/application/RL.MigrationManifest.pas").read_text()
package = Path("src/infrastructure/RL.PackagedMigrationSource.pas").read_text()
files = sorted(Path("database").glob("00[1-9]_*.sql"))
assert len(files) == 9
for n, path in enumerate(files, 1):
    assert path.name.startswith(f"{n:03}_")
    raw = path.read_bytes()
    if n < 9:
        original = subprocess.check_output(["git", "show", f"{baseline}:{path.as_posix()}"])
        row = active['migrations'][n-1]
        assert sha256(original).hexdigest() == row['original_sha256']
        assert sha256(raw).hexdigest() == row['active_sha256']
        if n not in (2,3,5):
            assert raw == original
    key = re.search(r"(\w+Migration)File = '" + re.escape(path.as_posix()) + "'", manifest)[1]
    digest = sha256(raw).hexdigest()
    assert f"{key}SHA256 = '{digest}'" in manifest
    assert f"Result[{n-1}].Version := {n};" in manifest
    assert f"Result[{n-1}].Checksum := {key}SHA256;" in manifest
    assert f"{n}: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, {key}File));" in package
    print(path.name, digest)
assert "SetLength(Result, 16);" in manifest  # active package extends retained R2 nine-version prefix

prior = "\n".join(p.read_text() for p in files[:-1])
sql = files[-1].read_text()
assert b"\r" not in raw
# Match ParsePackagedMigration, which discards full-line comments within blocks.
blocks = [re.sub(r"(?m)^\s*--.*$", "", b).strip() for b in sql.split("-- @statement\n")[1:]]
objects = set(re.findall(r"^CREATE (?:GLOBAL TEMPORARY )?(?:TABLE|PROCEDURE|EXCEPTION|ROLE|FUNCTION|TRIGGER) (\w+)", prior, re.M))
grants = set()
procedures = {}
for b in blocks:
    assert b.endswith(";") and b.count("(") == b.count(")"), b[:80]
    if b.startswith(("CREATE PROCEDURE", "CREATE TRIGGER", "EXECUTE BLOCK AS\nBEGIN")):
        assert b.endswith("\nEND;")
    else:
        assert ";" not in b[:-1]
    if b.startswith("ALTER TABLE"):
        assert b.split()[2] in objects
        assert re.fullmatch(r"ALTER TABLE \w+ ADD (\w+) (?:CHAR\(\d+\)|VARCHAR\(\d+\)|INTEGER|SMALLINT DEFAULT 0 NOT NULL CHECK \(\1 IN \(0,1\)\));", b)
    else:
        assert b.startswith(("CREATE TABLE ", "CREATE GLOBAL TEMPORARY TABLE ", "CREATE UNIQUE INDEX ",
                             "CREATE PROCEDURE ", "CREATE TRIGGER ", "GRANT ", "EXECUTE BLOCK AS\nBEGIN",
                             "REVOKE EXECUTE ON PROCEDURE "))
    for obj in re.findall(r"(?:REFERENCES|EXECUTE PROCEDURE|INDEX \w+ ON|TRIGGER \w+ FOR) (\w+)", b):
        assert obj in objects, obj
    if b.startswith("CREATE "):
        name = re.match(r"CREATE (?:GLOBAL TEMPORARY TABLE|UNIQUE INDEX|\w+) (\w+)", b)[1]
        assert name not in objects, name
        objects.add(name)
        if b.startswith(("CREATE PROCEDURE ", "CREATE TRIGGER ")):
            procedures[name] = b
            if b.startswith("CREATE PROCEDURE"):
                assert "SQL SECURITY INVOKER" in b
    if b.startswith("GRANT "):
        action, obj, targets = re.fullmatch(
            r"GRANT (\w+)(?: \([^)]+\))? ON (?:(?:PROCEDURE|EXCEPTION|FUNCTION) )?(\w+) TO (.*);",
            b, re.S).groups()
        assert obj in objects, obj
        for target in targets.split(","):
            kind, who = target.split()
            assert who in objects, who
            if kind == "ROLE":
                assert (action == "EXECUTE" and obj.startswith("RL_PRINT_")) or (
                    action == "INSERT" and obj == "RL_PRINT_SELECTION")
            grants.add((action, obj, who))

# Firebird requires UPDATE as well as SELECT for WITH LOCK.
for who, tables in {
    "RL_REQUIRE_ACTOR": ("APP_USER",),
    "RL_REQUIRE_AGENT": ("RL_QUEUE_GATE", "PRINT_AGENT"),
    "RL_PRINT_VALIDATE": ("DISPATCH", "RL_PRINT_APPROVAL", "RL_ISSUE_CONTEXT", "PRINTER_PROFILE"),
}.items():
    for table in tables:
        assert ("UPDATE", table, who) in grants, (table, who)
for name in ("RL_PRINT_ENQUEUE", "RL_PRINT_ROTATE"):
    assert procedures[name].count("#-[0-9A-F]") == 4 and "ESCAPE '#'" in procedures[name]
for who, b in procedures.items():
    for action, pattern in [
        ("EXECUTE", r"EXECUTE PROCEDURE (\w+)"),
        ("USAGE", r"EXCEPTION (\w+)"),
        ("SELECT", r"(?:\bJOIN|(?<!DISTINCT )\bFROM) ([A-Z]\w*)"),
        ("UPDATE", r"UPDATE (\w+) SET"),
        ("INSERT", r"INSERT INTO (\w+)"),
    ]:
        for obj in re.findall(pattern, b):
            assert (action, obj, who) in grants, (action, obj, who)
    if "RL_JSON_STRING(" in b:
        assert ("EXECUTE", "RL_JSON_STRING", who) in grants
for name in ("RL_AGENT_HEARTBEAT", "RL_CLAIM_ATTEMPT", "RL_READ_CLAIM", "RL_FINISH_ATTEMPT"):
    assert f"GRANT EXECUTE ON PROCEDURE {name} TO ROLE RL_AGENT;" in prior
    assert f"REVOKE EXECUTE ON PROCEDURE {name} FROM ROLE RL_AGENT;" in blocks
for role, expected in {
    "OPERATOR": "LOOKUP ENQUEUE STATUS OBSERVE",
    "SUPERVISOR": "LOOKUP ENQUEUE STATUS OBSERVE CANCEL RECOVER RECONCILE RELEASE",
    "ADMIN": "ROTATE",
    "AGENT": "CLAIM ARM READ FINISH RECEIPT HEARTBEAT",
}.items():
    actual = {obj for action, obj, who in grants if who == "RL_"+role and action == "EXECUTE"}
    assert actual == {"RL_PRINT_"+s for s in expected.split()}, actual
print(len(blocks), "blocks,", len(procedures), "procedure/trigger bodies,", len(grants), "grant edges")

for directory, unit, runner, fixture, count in (
    ("unit", "PrintQueueTests", "RadheFoundationTests", "TPrintQueueTests", 13),
    ("integration", "T05AFirebirdTests", "RadheT05AIntegration", "TT05AFirebirdTests", 36),
):
    root = Path("tests") / directory
    body = (root / f"RL.{unit}.pas").read_text()
    dpr = (root / (runner+".dpr")).read_text()
    assert f"RegisterTestFixture({fixture})" in dpr and f"RL.{unit} in " in dpr
    if directory == "integration":
        assert f"<MainSource>{runner}.dpr</MainSource>" in (root / (runner+".dproj")).read_text()
    for source in re.findall(r" in '([^']+\.pas)'", dpr):
        assert (root / source.replace("\\", "/")).is_file(), source
    tests = re.findall(r"\[Test\] procedure (\w+);", body)
    assert len(tests) == len(set(tests)) == count
    for name in tests:
        assert body.count(f"procedure {fixture}.{name};") == 1
    if directory == "integration":
        assert f"ExpectedPassCount = {count};" in dpr
        for name in re.findall(r"\bRL_PRINT_[A-Z_]+", body):
            assert name in objects, name
    print(fixture, count, "registered methods")
print("Static checks only. No native SQL, compiler, tests or printer executed.")
