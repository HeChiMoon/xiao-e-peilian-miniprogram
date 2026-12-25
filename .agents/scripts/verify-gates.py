# Docs: https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Code-Notes#verify-gates
import argparse
import ast
import io
import json
import os
import re
import sys
import tokenize
from pathlib import Path
from urllib.parse import unquote, urlparse

URL_RE = re.compile(r"(?:https?://|file:///)[^\s\"'<>]+", re.IGNORECASE)
CODING_RE = re.compile(r"^#.*coding[:=]\s*[-\w.]+", re.IGNORECASE)
SECRET_PATTERNS = [
    re.compile(r"\bsk-[A-Za-z0-9_\-]{16,}\b"),
    re.compile(r"\bAKIA[0-9A-Z]{16}\b"),
    re.compile(r"\bghp_[A-Za-z0-9]{20,}\b"),
    re.compile(r"Bearer\s+[A-Za-z0-9_\-\.=+/]{24,}", re.IGNORECASE),
]
EXTERNAL_SIDE_EFFECT_RE = re.compile(
    r"(?:^|[;&|]\s*)(?:git\s+push\b|tcb\s+fn\s+deploy\b|cloudbase\s+functions:deploy\b|gh\s+pr\s+create\b|npm\s+publish\b)",
    re.IGNORECASE,
)


def find_agents_config(workspace: Path):
    for rel in ("multi-agent/config/agents.json", "04-多智能体/config/agents.json"):
        p = workspace / rel
        if p.is_file():
            return p
    return None


def load_json_safe(path: Path):
    try:
        return json.loads(path.read_text(encoding="utf-8-sig")), None
    except Exception as exc:
        return None, str(exc)


def normalize_path(path_str: str, base: Path) -> Path:
    p = Path(path_str)
    if not p.is_absolute():
        p = base / p
    return Path(os.path.normcase(os.path.abspath(str(p))))


def is_under(target: Path, directory: Path) -> bool:
    t = str(target).rstrip("\\/")
    d = str(directory).rstrip("\\/")
    return t == d or t.startswith(d + os.sep)


def file_url_to_path_and_anchor(url: str):
    parsed = urlparse(url)
    if parsed.scheme.lower() != "file":
        return None, None
    raw_path = unquote(parsed.path or "")
    if re.match(r"^/[A-Za-z]:/", raw_path):
        raw_path = raw_path[1:]
    return Path(raw_path), parsed.fragment or ""


def check_file_url_exists(url: str):
    if not url.lower().startswith("file:///"):
        return True, None
    target, anchor = file_url_to_path_and_anchor(url)
    if target is None or not target.exists():
        return False, f"missing file target: {url}"
    if anchor and target.is_file():
        text = target.read_text(encoding="utf-8-sig", errors="replace")
        pat = re.compile(r"(?im)^#{1,6}\s+.*?" + re.escape(anchor) + r"\s*$")
        if not pat.search(text) and f'id="{anchor}"' not in text:
            return False, f"missing anchor #{anchor} in {target}"
    return True, None


def scan_python_file(path: Path):
    issues = []
    text = path.read_text(encoding="utf-8-sig")
    try:
        tree = ast.parse(text, filename=str(path))
    except SyntaxError as exc:
        issues.append(f"python syntax error at line {exc.lineno}: {exc.msg}")
        return issues

    for node in ast.walk(tree):
        if isinstance(node, (ast.Module, ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef)):
            if node.body and isinstance(node.body[0], ast.Expr):
                val = node.body[0].value
                if isinstance(val, ast.Constant) and isinstance(val.value, str):
                    issues.append(f"python docstring disallowed at line {node.body[0].lineno}")

    try:
        tokens = tokenize.generate_tokens(io.StringIO(text).readline)
        for tok in tokens:
            if tok.type == tokenize.COMMENT:
                lineno = tok.start[0]
                comment = tok.string.strip()
                if lineno == 1 and comment.startswith("#!"):
                    continue
                if lineno <= 2 and CODING_RE.match(comment):
                    continue
                if not URL_RE.search(comment):
                    issues.append(f"non-URL python comment at line {lineno}")
                else:
                    for m in URL_RE.finditer(comment):
                        ok, err = check_file_url_exists(m.group(0))
                        if not ok:
                            issues.append(f"broken URL at line {lineno}: {err}")
    except tokenize.TokenError as exc:
        issues.append(f"python tokenize error: {exc}")
    return issues


def scan_ps1_or_js_file(path: Path):
    issues = []
    ext = path.suffix.lower()
    lines = path.read_text(encoding="utf-8-sig").splitlines()
    in_block = False
    block_start_line = 0
    block_buf = []
    for idx, raw in enumerate(lines, 1):
        s = raw.strip()
        if ext == ".ps1":
            if in_block:
                block_buf.append(s)
                if "#>" in s:
                    if not URL_RE.search("\n".join(block_buf)):
                        issues.append(f"non-URL ps1 block comment at line {block_start_line}")
                    in_block = False
                    block_buf = []
                continue
            if s.startswith("<#"):
                in_block = True
                block_start_line = idx
                block_buf = [s]
                if "#>" in s[2:]:
                    if not URL_RE.search(s):
                        issues.append(f"non-URL ps1 block comment at line {idx}")
                    in_block = False
                    block_buf = []
                continue
            if s.startswith("#"):
                if not URL_RE.search(s):
                    issues.append(f"non-URL ps1 comment at line {idx}")
                else:
                    for m in URL_RE.finditer(s):
                        ok, err = check_file_url_exists(m.group(0))
                        if not ok:
                            issues.append(f"broken URL at line {idx}: {err}")
        else:
            if in_block:
                block_buf.append(s)
                if "*/" in s:
                    if not URL_RE.search("\n".join(block_buf)):
                        issues.append(f"non-URL js block comment at line {block_start_line}")
                    in_block = False
                    block_buf = []
                continue
            if s.startswith("/*"):
                in_block = True
                block_start_line = idx
                block_buf = [s]
                if "*/" in s[2:]:
                    if not URL_RE.search(s):
                        issues.append(f"non-URL js block comment at line {idx}")
                    in_block = False
                    block_buf = []
                continue
            if s.startswith("//"):
                if not URL_RE.search(s):
                    issues.append(f"non-URL js comment at line {idx}")
                else:
                    for m in URL_RE.finditer(s):
                        ok, err = check_file_url_exists(m.group(0))
                        if not ok:
                            issues.append(f"broken URL at line {idx}: {err}")
    return issues


def scan_secrets_in_dir(base_dir: Path):
    hits = []
    if not base_dir.is_dir():
        return hits
    for p in base_dir.rglob("*"):
        if not p.is_file():
            continue
        if p.suffix.lower() not in {".md", ".json", ".ps1", ".py", ".mdc", ".txt", ".js", ".mjs"}:
            continue
        text = p.read_text(encoding="utf-8-sig", errors="replace")
        for pat in SECRET_PATTERNS:
            for m in pat.finditer(text):
                token = m.group(0)
                if "REDACTED" in token or "xxxx" in token.lower():
                    continue
                hits.append(f"possible secret in {p}: {token[:10]}...")
    return hits


def run_cli_checks(workspace: Path, extra_paths=None):
    findings = []
    checked_scripts = 0
    cfg_path = find_agents_config(workspace)
    cfg = None
    multi_agent_root = None

    if cfg_path is not None:
        multi_agent_root = cfg_path.parent.parent
        cfg, err = load_json_safe(cfg_path)
        if err:
            findings.append(f"invalid agents.json ({cfg_path}): {err}")
        else:
            for key in ("external_docs_url", "code_notes_url"):
                u = cfg.get(key)
                if isinstance(u, str) and u.strip():
                    ok, uerr = check_file_url_exists(u.strip())
                    if not ok:
                        findings.append(f"agents.json {key}: {uerr}")
            for agent in cfg.get("agents", []):
                for field in ("wrapper_script", "subagent_file"):
                    rel = agent.get(field)
                    if rel and not (workspace / rel).is_file():
                        findings.append(f"agents.json missing {field}: {rel}")
                u = agent.get("external_doc_url")
                if isinstance(u, str) and u.strip():
                    ok, uerr = check_file_url_exists(u.strip())
                    if not ok:
                        findings.append(f"agents.json agent url: {uerr}")

        rec_readme = multi_agent_root / "records" / "README.md"
        if rec_readme.exists():
            findings.append(f"disallowed file exists: {rec_readme}")

    hooks_path = workspace / ".agents" / "hooks.json"
    if hooks_path.is_file():
        hooks_data, herr = load_json_safe(hooks_path)
        if herr:
            findings.append(f"invalid hooks.json: {herr}")
        elif not isinstance(hooks_data, dict):
            findings.append("hooks.json root must be a JSON object")
        elif "hooks" in hooks_data and len(hooks_data) == 1:
            findings.append("hooks.json uses invalid wrapper key 'hooks'; top-level keys must be named hook identifiers")

    scan_roots = [workspace / ".agents" / "scripts"]
    if extra_paths:
        for ep in extra_paths:
            if ep.strip():
                scan_roots.append(normalize_path(ep.strip(), workspace))

    seen = set()
    for root in scan_roots:
        targets = [root] if root.is_file() else (list(root.rglob("*")) if root.is_dir() else [])
        for f in targets:
            if not f.is_file():
                continue
            norm = os.path.normcase(os.path.abspath(str(f)))
            if norm in seen:
                continue
            seen.add(norm)
            ext = f.suffix.lower()
            if ext == ".py":
                checked_scripts += 1
                for issue in scan_python_file(f):
                    findings.append(f"{f}: {issue}")
            elif ext in {".ps1", ".js", ".mjs"}:
                checked_scripts += 1
                for issue in scan_ps1_or_js_file(f):
                    findings.append(f"{f}: {issue}")

    findings.extend(scan_secrets_in_dir(workspace / ".agents"))
    if multi_agent_root is not None:
        findings.extend(scan_secrets_in_dir(multi_agent_root))

    return {
        "ok": len(findings) == 0,
        "workspace": str(workspace),
        "checked_scripts": checked_scripts,
        "findings": findings,
    }


def resolve_workspace_from_hook(payload: dict) -> Path:
    ws_list = payload.get("workspacePaths") or []
    if ws_list:
        return Path(ws_list[0])
    cwd = payload.get("cwd")
    if cwd:
        return Path(cwd)
    return Path(__file__).resolve().parents[2]


def handle_pre_tool(payload: dict) -> dict:
    workspace = resolve_workspace_from_hook(payload)
    tool_call = payload.get("toolCall") or {}
    name = (tool_call.get("name") or "").lower()
    args = tool_call.get("args") or {}

    cfg_path = find_agents_config(workspace)
    protected = []
    records_readme = None
    if cfg_path is not None:
        records_readme = normalize_path(str(cfg_path.parent.parent / "records" / "README.md"), workspace)
        cfg, _ = load_json_safe(cfg_path)
        if isinstance(cfg, dict):
            for rel in cfg.get("protected_dirs", []):
                if isinstance(rel, str) and rel.strip():
                    protected.append(normalize_path(rel.strip(), workspace))

    if name in {"write_file", "edit_file"}:
        target_str = args.get("Path") or args.get("path") or ""
        if target_str:
            target = normalize_path(target_str, workspace)
            if records_readme is not None and target == records_readme:
                return {
                    "decision": "deny",
                    "reason": "Blocked by multi-agent policy: do not create records/README.md.",
                }
            for pdir in protected:
                if is_under(target, pdir):
                    return {
                        "decision": "deny",
                        "reason": f"Blocked by multi-agent policy: {target_str} is inside protected read-only path.",
                    }

    if name == "run_command":
        cmd = args.get("CommandLine") or args.get("commandLine") or ""
        if EXTERNAL_SIDE_EFFECT_RE.search(cmd):
            return {
                "decision": "ask",
                "reason": "External side-effect detected (push/deploy/publish). Preview and confirm before executing.",
            }

    return {"decision": "allow"}


def handle_stop(payload: dict) -> dict:
    if payload.get("continuationActive"):
        return {"decision": "allow"}
    reason = payload.get("terminationReason") or ""
    if reason and reason != "NO_TOOL_CALL":
        return {"decision": "allow"}
    workspace = resolve_workspace_from_hook(payload)
    result = run_cli_checks(workspace)
    if not result["ok"]:
        summary = "; ".join(result["findings"][:5])
        return {
            "decision": "continue",
            "reason": f"Multi-agent gate failed ({len(result['findings'])} finding(s)): {summary}",
        }
    return {"decision": "allow"}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", choices=("cli", "pre-tool", "stop"), default="cli")
    parser.add_argument("--workspace", default="")
    parser.add_argument("--check-paths", default="")
    args = parser.parse_args()

    if args.mode == "cli":
        ws = Path(args.workspace).resolve() if args.workspace else Path(__file__).resolve().parents[2]
        extras = [p for p in args.check_paths.split(",") if p.strip()] if args.check_paths else []
        res = run_cli_checks(ws, extras)
        sys.stdout.write(json.dumps(res, ensure_ascii=False, indent=2) + "\n")
        sys.exit(0 if res["ok"] else 1)

    raw = sys.stdin.read()
    try:
        payload = json.loads(raw) if raw.strip() else {}
    except Exception:
        payload = {}

    out = handle_pre_tool(payload) if args.mode == "pre-tool" else handle_stop(payload)
    sys.stdout.write(json.dumps(out, ensure_ascii=False) + "\n")
    sys.exit(0)


if __name__ == "__main__":
    main()
