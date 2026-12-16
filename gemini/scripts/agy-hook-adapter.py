#!/usr/bin/env python3
"""Portable Antigravity <-> Claude hook protocol adapter (stdlib-only).

Translates Antigravity camelCase protojson hook events (SessionStart,
PreInvocation, PreToolUse, PostToolUse) into Claude Code hook payloads
understood by ~/.claude/hooks/*.sh and optional ~/.claude/rag-index/*.sh,
and translates their responses back into strict Antigravity protojson.
"""

from __future__ import annotations

import json
import os
import re
import socket
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

HOME = Path.home()
CLAUDE_DIR = Path(os.environ.get("CLAUDE_DIR") or (HOME / ".claude"))
CLAUDE_ENV_DIR = Path(os.environ.get("CLAUDE_ENV_DIR") or (HOME / ".claude-env"))
HOOKS_DIR = CLAUDE_DIR / "hooks"
RAG_DIR = CLAUDE_DIR / "rag-index"


def load_harness_env() -> dict[str, str]:
    """Merge env vars from claude settings into os.environ."""
    env = dict(os.environ)
    host = socket.gethostname().split(".")[0]
    candidates = [
        CLAUDE_ENV_DIR / "settings" / "shared.json",
        CLAUDE_ENV_DIR / "settings" / "machines" / f"{host}.json",
        CLAUDE_DIR / "settings.json",
    ]
    for cfg in candidates:
        if not cfg.is_file():
            continue
        try:
            data = json.loads(cfg.read_text(encoding="utf-8"))
        except Exception:
            continue
        for k, v in (data.get("env") or {}).items():
            if isinstance(k, str) and isinstance(v, str):
                env.setdefault(k, v)
                if k == "DEV_ROOT":
                    env[k] = v
    return env


HARNESS_ENV = load_harness_env()


def read_stdin_json() -> dict[str, Any]:
    raw = sys.stdin.read()
    if not raw.strip():
        return {}
    try:
        data = json.loads(raw)
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def emit(obj: dict[str, Any]) -> None:
    sys.stdout.write(json.dumps(obj, ensure_ascii=False))
    sys.stdout.flush()


def parse_json_maybe(text: str) -> dict[str, Any]:
    text = text.strip()
    if not text:
        return {}
    try:
        data = json.loads(text)
        return data if isinstance(data, dict) else {}
    except Exception:
        for line in reversed(text.splitlines()):
            line = line.strip()
            if line.startswith("{") and line.endswith("}"):
                try:
                    data = json.loads(line)
                    if isinstance(data, dict):
                        return data
                except Exception:
                    continue
        return {}


def run_script(
    cmd: list[str],
    payload: dict[str, Any] | None = None,
    cwd: str | None = None,
    timeout: float = 10.0,
    extra_env: dict[str, str] | None = None,
) -> tuple[int, str, str]:
    run_cwd = cwd if (cwd and os.path.isdir(cwd)) else None
    stdin_text = json.dumps(payload) if payload is not None else ""
    env = HARNESS_ENV if extra_env is None else {**HARNESS_ENV, **extra_env}
    try:
        proc = subprocess.run(
            cmd,
            input=stdin_text,
            capture_output=True,
            text=True,
            cwd=run_cwd,
            env=env,
            timeout=timeout,
        )
        return proc.returncode, proc.stdout or "", proc.stderr or ""
    except subprocess.TimeoutExpired:
        return 124, "", ""
    except OSError:
        return 127, "", ""


def run_claude_hook(
    script_path: Path,
    payload: dict[str, Any],
    cwd: str | None = None,
    timeout: float = 10.0,
    extra_env: dict[str, str] | None = None,
) -> tuple[int, str, str]:
    if not script_path.is_file():
        return 0, "", ""
    return run_script(
        ["bash", str(script_path)],
        payload=payload,
        cwd=cwd,
        timeout=timeout,
        extra_env=extra_env,
    )


def handle_session_start(data: dict[str, Any]) -> dict[str, Any]:
    cwd = data.get("cwd") or ""
    steps: list[dict[str, Any]] = []

    sync_bin = CLAUDE_ENV_DIR / "bin" / "sync"
    if sync_bin.is_file() and os.access(sync_bin, os.X_OK):
        run_script([str(sync_bin), "pull"], payload=None, cwd=cwd, timeout=12.0)

    drift_hook = RAG_DIR / "sessionstart-drift-reindex.sh"
    if drift_hook.is_file() and os.access(drift_hook, os.X_OK):
        run_claude_hook(drift_hook, {}, cwd=cwd, timeout=6.0)

    rc, stdout, _ = run_claude_hook(
        HOOKS_DIR / "harness-vitals.sh", {}, cwd=cwd, timeout=10.0
    )
    if rc == 0 and stdout.strip():
        parsed = parse_json_maybe(stdout)
        user_msg = parsed.get("systemMessage") or ""
        hso = parsed.get("hookSpecificOutput") or {}
        model_msg = hso.get("additionalContext") or ""
        if user_msg or model_msg:
            step: dict[str, Any] = {"systemMessage": model_msg}
            if user_msg:
                step["metadata"] = {"user_markdown": user_msg}
            steps.append({"systemMessage": step})
        elif not parsed:
            steps.append({"systemMessage": {"systemMessage": stdout.strip()}})

    handoffs_bin = CLAUDE_DIR / "skills" / "handoff" / "bin" / "handoffs"
    if handoffs_bin.is_file() and os.access(handoffs_bin, os.X_OK):
        rc, stdout, _ = run_script(
            [str(handoffs_bin), "hook"], payload=None, cwd=cwd, timeout=5.0
        )
        if rc == 0 and stdout.strip():
            steps.append({"systemMessage": {"systemMessage": stdout.strip()}})

    return {"injectSteps": steps} if steps else {}


DEPTH_RE = re.compile(
    r"research[- ]and[- ]decide|critic|audit[- ]deep|three[- ]man[- ]team|"
    r"architecture decision|security review|root cause|trade[- ]?off|"
    r"evaluate (the )?(option|alternative|approach)|design (the|a) (system|architecture)|"
    r"\badr\b|incident|postmortem|escalat|multi[- ]agent|multi[- ]layer refactor",
    re.IGNORECASE,
)
XHIGH_RE = re.compile(
    r"architecture decision|\badr\b|multi[- ]layer refactor|security (audit|review)|"
    r"three[- ]man[- ]team|research[- ]and[- ]decide|postmortem",
    re.IGNORECASE,
)


def agy_model_effort_router(data: dict[str, Any]) -> str:
    """Antigravity-native equivalent of model-tier-router.sh (standards/model-tiering.md)."""
    prompt = (data.get("lastUserInput") or "").strip()
    if len(prompt) < 30 or prompt.startswith("/"):
        return ""

    model = str(data.get("modelName") or "").lower()
    if not model or model == "auto":
        return ""

    sid = re.sub(r"[^A-Za-z0-9_-]", "", str(data.get("conversationId") or "")) or "nosession"
    state_dir = CLAUDE_DIR / "state" / "agy-model-router"
    try:
        state_dir.mkdir(parents=True, exist_ok=True)
        cutoff = time.time() - 30 * 86400
        for p in state_dir.iterdir():
            if p.is_file() and p.stat().st_mtime < cutoff:
                p.unlink(missing_ok=True)
    except OSError:
        return ""

    state_file = state_dir / sid
    fired = ""
    try:
        if state_file.is_file():
            fired = state_file.read_text(encoding="utf-8")
    except OSError:
        fired = ""

    is_orch = "orchestrator" in model
    is_xhigh = "xhigh" in model or "extra" in model
    is_high = ("high" in model) and not is_xhigh
    is_apex_family = any(k in model for k in ("neon", "opus", "fable"))

    is_xhigh_prompt = bool(XHIGH_RE.search(prompt))
    is_depth_prompt = is_xhigh_prompt or bool(DEPTH_RE.search(prompt))

    advice = ""
    tag = ""
    if is_xhigh_prompt and is_apex_family and not is_xhigh and not is_orch and "effort-xhigh" not in fired:
        advice = (
            f"Model/effort router (model-tiering.md): architecture/ADR/security prompt on `{model}`. "
            "Raise effort before tier: use `/effort xhigh` (or `/model gemini-4-neon-xhigh`). (once per session)"
        )
        tag = "effort-xhigh"
    elif is_depth_prompt and not is_apex_family and not is_orch and "depth-up" not in fired:
        advice = (
            f"Model/effort router (model-tiering.md): depth-requiring prompt on `{model}`. "
            "Consider `/model gemini-pro-orchestrator-neon` or `/model gemini-4-neon-high` at the next task boundary. (once per session)"
        )
        tag = "depth-up"
    elif not is_depth_prompt and is_apex_family and (is_high or is_xhigh) and not is_orch and "routine-down" not in fired:
        advice = (
            f"Model/effort router (model-tiering.md): routine prompt on standalone `{model}`. "
            "Consider `/model gemini-pro-orchestrator-neon` (Orchestrator: Neon planner + fast executor) "
            "or `/effort medium`. (once per session)"
        )
        tag = "routine-down"

    if not advice:
        return ""
    try:
        state_file.write_text((fired + " " + tag).strip(), encoding="utf-8")
    except OSError:
        pass
    return advice


def handle_pre_invocation(data: dict[str, Any]) -> dict[str, Any]:
    if data.get("invocationNum", 0) != 0:
        return {}

    prompt = data.get("lastUserInput") or ""
    sid = data.get("conversationId") or "nosession"
    cwd = data.get("cwd") or ""
    transcript = data.get("transcriptPath") or ""
    claude_payload = {
        "prompt": prompt,
        "session_id": sid,
        "cwd": cwd,
        "transcript_path": transcript,
    }

    model_parts: list[str] = []
    user_parts: list[str] = []

    for script_name in ("mode-reminder.sh", "composite-router.sh", "team-mode-guard.sh"):
        rc, stdout, _ = run_claude_hook(
            HOOKS_DIR / script_name, claude_payload, cwd=cwd, timeout=4.0
        )
        if rc != 0 or not stdout.strip():
            continue
        parsed = parse_json_maybe(stdout)
        hso = parsed.get("hookSpecificOutput") or {}
        ctx = hso.get("additionalContext") or ""
        sys_msg = parsed.get("systemMessage") or ""
        if ctx:
            model_parts.append(ctx.strip())
        if sys_msg:
            user_parts.append(sys_msg.strip())
            if not ctx:
                model_parts.append(sys_msg.strip())

    autorecall = RAG_DIR / "autorecall-hook.sh"
    if autorecall.is_file() and os.access(autorecall, os.X_OK):
        rc, stdout, _ = run_claude_hook(autorecall, claude_payload, cwd=cwd, timeout=3.5)
        if rc == 0 and stdout.strip():
            model_parts.append(stdout.strip())

    router_hint = agy_model_effort_router(data)
    if router_hint:
        user_parts.append(router_hint)

    if not model_parts and not user_parts:
        return {}

    step: dict[str, Any] = {"systemMessage": "\n".join(model_parts)}
    if user_parts:
        step["metadata"] = {"user_markdown": "\n\n".join(user_parts)}
    return {"injectSteps": [{"systemMessage": step}]}


def translate_tool_call(
    name: str, args: dict[str, Any]
) -> tuple[str, dict[str, Any]]:
    if name == "run_command":
        return "Bash", {"command": args.get("CommandLine", "")}
    if name == "read_file":
        return "Read", {"file_path": args.get("Path", "")}
    if name == "grep_search":
        includes = args.get("Includes")
        glob_val = ""
        if isinstance(includes, list) and includes:
            glob_val = str(includes[0])
        elif isinstance(includes, str):
            glob_val = includes
        return "Grep", {
            "pattern": args.get("Query", ""),
            "path": args.get("SearchPath", ""),
            "glob": glob_val,
        }
    if name == "write_file":
        return "Write", {
            "file_path": args.get("Path", ""),
            "content": args.get("Content", ""),
        }
    if name == "edit_file":
        edits = args.get("Edits")
        if isinstance(edits, list):
            return "MultiEdit", {
                "file_path": args.get("Path", ""),
                "edits": [
                    {
                        "old_string": e.get("Target", ""),
                        "new_string": e.get("Replacement", ""),
                    }
                    for e in edits
                    if isinstance(e, dict)
                ],
            }
        return "Edit", {
            "file_path": args.get("Path", ""),
            "old_string": args.get("Target", ""),
            "new_string": args.get("Replacement", ""),
        }
    if name == "invoke_subagent":
        tname = str(args.get("TypeName") or "")
        mapped_type = "Explore" if tname == "research" else (
            "general-purpose" if tname == "self" else tname
        )
        role = str(args.get("Role") or "")
        prompt_head = str(args.get("Prompt") or "")[:120]
        desc = f"{role}: {prompt_head}".strip(": ")
        return "Agent", {"subagent_type": mapped_type, "description": desc}
    if name == "search_web":
        ti: dict[str, Any] = {"text": args.get("query", "")}
        domain = args.get("domain")
        if isinstance(domain, str) and domain.strip():
            ti["url"] = domain.strip()
        return "WebFetch", ti
    return name, dict(args)


def translate_updated_input(
    agy_tool: str, orig_args: dict[str, Any], updated: dict[str, Any]
) -> dict[str, Any]:
    overwrite: dict[str, Any] = {}
    if agy_tool == "write_file" and isinstance(updated.get("content"), str):
        overwrite["Content"] = updated["content"]
    elif agy_tool == "edit_file":
        if isinstance(orig_args.get("Edits"), list) and isinstance(
            updated.get("edits"), list
        ):
            overwrite["Edits"] = [
                {
                    "Target": e.get("old_string", ""),
                    "Replacement": e.get("new_string", ""),
                }
                for e in updated["edits"]
                if isinstance(e, dict)
            ]
        elif isinstance(updated.get("new_string"), str):
            overwrite["Replacement"] = updated["new_string"]
    return overwrite


def handle_pre_tool_use(data: dict[str, Any]) -> dict[str, Any]:
    tc = data.get("toolCall") or {}
    name = tc.get("name") or ""
    args = tc.get("args") if isinstance(tc.get("args"), dict) else {}
    cwd = data.get("cwd") or ""

    if name == "run_command":
        scripts = [
            "block-secret-reads.sh",
            "tokenward-guard.sh",
            "egress-guard.sh",
            "check-pr-automation-halt.sh",
            "t2-gate-detect.sh",
        ]
    elif name in ("read_file", "grep_search"):
        scripts = ["block-secret-reads.sh", "tokenward-guard.sh"]
    elif name in ("write_file", "edit_file"):
        scripts = [
            "protect-files.sh",
            "tokenward-guard.sh",
            "memory-write-guard.sh",
            "t2-gate-detect.sh",
        ]
    elif name == "invoke_subagent":
        scripts = ["check-analysis-agent-type.sh"]
    elif name == "search_web" or name.startswith("browser_") or name.startswith("mcp__"):
        scripts = ["egress-guard.sh"]
    else:
        return {"decision": "allow"}

    claude_tool, claude_input = translate_tool_call(name, args)
    claude_payload = {
        "tool_name": claude_tool,
        "tool_input": claude_input,
        "cwd": cwd,
    }

    ask_reason = ""
    overwrite: dict[str, Any] = {}
    overwrite_reason = ""

    for script_name in scripts:
        rc, stdout, stderr = run_claude_hook(
            HOOKS_DIR / script_name, claude_payload, cwd=cwd, timeout=12.0
        )
        if rc == 2:
            reason = (stderr or stdout).strip() or f"Blocked by {script_name}"
            return {"decision": "deny", "reason": reason}

        if not stdout.strip():
            continue

        parsed = parse_json_maybe(stdout)
        hso = parsed.get("hookSpecificOutput") or {}
        decision = hso.get("permissionDecision") or ""
        reason = (hso.get("permissionDecisionReason") or "").strip()

        if decision == "deny":
            return {"decision": "deny", "reason": reason or f"Blocked by {script_name}"}
        if decision == "ask" and not ask_reason:
            ask_reason = reason or f"Confirmation required by {script_name}"

        updated = hso.get("updatedInput")
        if isinstance(updated, dict):
            mapped = translate_updated_input(name, args, updated)
            if mapped:
                overwrite.update(mapped)
                overwrite_reason = reason or f"Input sanitized by {script_name}"

    if ask_reason:
        res: dict[str, Any] = {"decision": "ask", "reason": ask_reason}
        if overwrite:
            res["overwrite"] = overwrite
        return res

    if overwrite:
        res = {"decision": "allow", "overwrite": overwrite}
        if overwrite_reason:
            res["reason"] = overwrite_reason
        return res

    return {"decision": "allow"}


def handle_post_tool_use(data: dict[str, Any]) -> dict[str, Any]:
    tc = data.get("toolCall") or {}
    name = tc.get("name") or ""
    args = tc.get("args") if isinstance(tc.get("args"), dict) else {}
    path = str(args.get("Path") or "")
    cwd = data.get("cwd") or ""

    if name not in ("write_file", "edit_file") or not path:
        return {}

    claude_tool = "Write" if name == "write_file" else "Edit"
    claude_payload = {
        "tool_name": claude_tool,
        "tool_input": {"file_path": path},
        "cwd": cwd,
    }

    reindex_hook = RAG_DIR / "reindex-hook.sh"
    if reindex_hook.is_file() and os.access(reindex_hook, os.X_OK):
        run_claude_hook(reindex_hook, claude_payload, cwd=cwd, timeout=5.0)

    if not path.endswith("/SKILL.md"):
        return {}

    rc, stdout, stderr = run_claude_hook(
        HOOKS_DIR / "skill-quality-gate.sh", claude_payload, cwd=cwd, timeout=8.0
    )
    if rc == 2:
        msg = (stderr or stdout).strip() or "skill-quality-gate failed"
        return {
            "overwriteResult": f"SKILL QUALITY GATE BLOCKED:\n{msg}\nFix the SKILL.md issues before continuing."
        }
    parsed = parse_json_maybe(stdout)
    sys_msg = parsed.get("systemMessage") or ""
    if sys_msg:
        return {"overwriteResult": f"File updated. Warning: {sys_msg}"}
    return {}


def main() -> None:
    if len(sys.argv) < 2:
        emit({})
        return
    event = sys.argv[1]
    data = read_stdin_json()
    try:
        if event == "session-start":
            emit(handle_session_start(data))
        elif event == "pre-invocation":
            emit(handle_pre_invocation(data))
        elif event == "pre-tool-use":
            emit(handle_pre_tool_use(data))
        elif event == "post-tool-use":
            emit(handle_post_tool_use(data))
        else:
            emit({})
    except Exception:
        emit({"decision": "allow"} if event == "pre-tool-use" else {})


if __name__ == "__main__":
    main()
