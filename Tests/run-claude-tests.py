#!/usr/bin/env python3
"""Exercise the Claude /usage parser and reset-date parsing.

Usage: run-claude-tests.py [directory of claude_*.raw captures]
Set SWIFTC to use a specific compiler. On Linux, which has no Combine, a
minimal stand-in module is built so UsageStore.swift compiles unmodified.
"""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parent.parent
swiftc = os.environ.get("SWIFTC", "swiftc")
COMBINE_STUB = """
public protocol ObservableObject: AnyObject {}
@propertyWrapper public struct Published<Value> {
    public var wrappedValue: Value
    public init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
}
"""

with tempfile.TemporaryDirectory(prefix="claude-gauge-tests-") as temp:
    temp = Path(temp)
    env = dict(os.environ, CLANG_MODULE_CACHE_PATH=str(temp / "module-cache"))
    extra = []
    if sys.platform != "darwin":
        (temp / "Combine.swift").write_text(COMBINE_STUB)
        subprocess.run([swiftc, "-parse-as-library", "-emit-module", "-emit-library", "-static",
                        "-module-name", "Combine", "Combine.swift"], check=True, env=env, cwd=temp)
        extra = ["-I", str(temp), "-L", str(temp), "-lCombine"]
    sources = root / "AIFuelGauge/Sources"
    executable = temp / "tests"
    subprocess.run([swiftc, "-parse-as-library",
                    str(sources / "Models/UsageModels.swift"),
                    *(str(sources / "Services" / f"{name}.swift")
                      for name in ("QuotaFetcher", "CodexFetcher", "GrokFetcher", "UsageStore")),
                    str(root / "Tests/ClaudeParserTests.swift"),
                    *extra, "-o", str(executable)], check=True, env=env)
    sys.exit(subprocess.run([str(executable), *sys.argv[1:2]]).returncode)
