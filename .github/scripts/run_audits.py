"""Run all automated bug-hunting audit scripts in a single Python process.

Usage:
    python3 .github/scripts/run_audits.py [--dry-run] [--log-dir DIR]

Executes every `.github/scripts/audit_*.py` module sequentially in-process so
shared `_audit_common` caches (Lua file discovery and comment stripping) are
reused across all audits instead of spawning 15 separate interpreters. An
unexpected exception in one audit is logged without blocking the rest.
"""
import importlib.util
import pathlib
import sys
import traceback

SCRIPTS_DIR = pathlib.Path(__file__).resolve().parent


def main():
    if str(SCRIPTS_DIR) not in sys.path:
        sys.path.insert(0, str(SCRIPTS_DIR))

    forwarded = sys.argv[1:]
    scripts = sorted(SCRIPTS_DIR.glob("audit_*.py"))
    failures = []

    for script in scripts:
        mod_name = script.stem
        try:
            spec = importlib.util.spec_from_file_location(mod_name, script)
            if spec is None or spec.loader is None:
                raise RuntimeError(f"Could not load module spec for {script.name}")
            mod = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(mod)
            saved_argv = sys.argv
            try:
                sys.argv = [str(script), *forwarded]
                mod.main()
            finally:
                sys.argv = saved_argv
        except SystemExit as exc:
            if exc.code not in (None, 0):
                failures.append((script.name, f"SystemExit({exc.code})"))
                print(f"[run_audits] {script.name} exited with {exc.code}", file=sys.stderr)
        except Exception as exc:
            failures.append((script.name, f"{type(exc).__name__}: {exc}"))
            print(f"[run_audits] {script.name} raised {type(exc).__name__}: {exc}", file=sys.stderr)
            traceback.print_exc()

    print(f"[run_audits] Completed {len(scripts)} audit(s); crashes: {len(failures)}")
    if failures:
        for name, err in failures:
            print(f"  FAILED: {name}: {err}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
