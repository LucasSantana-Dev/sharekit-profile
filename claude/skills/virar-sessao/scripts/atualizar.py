#!/usr/bin/env python3
"""atualizar.py: atualiza marketplaces, plugins ligados e o checkout das skills.

  atualizar.py            executa e imprime uma linha por item
  atualizar.py --dry-run  so mostra o que faria (nao chama update, nao faz pull)

Plugins: so os ligados (enabled ou projectEnabled), cada um no seu scope.
Skills: ~/.agents/skills com `git pull --ff-only`, e so com a arvore limpa
(nunca stash: o stash e compartilhado entre sessoes e worktrees).
Saida: 0 tudo ok ou so pulados, 1 algum item falhou (o resto segue), 2 o claude CLI nao existe.
Pulado (arvore suja das skills) nao e falha: aparece no resumo em separado.
O update so vale numa sessao nova ("restart required to apply").
"""
import json
import shutil
import subprocess
import sys
from pathlib import Path

SKILLS = Path.home() / ".agents" / "skills"
TIMEOUT = 180
SCOPES = {"user", "project", "local", "managed"}  # os que o `plugin update --scope` aceita; synced fica fora


def rodar(cmd: list[str], cwd: Path | None = None) -> tuple[int, str]:
    try:
        r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True,
                           timeout=TIMEOUT, stdin=subprocess.DEVNULL)
        saida = (r.stdout + r.stderr).strip().splitlines()
        return r.returncode, saida[-1][:160] if saida else ""
    except subprocess.TimeoutExpired:
        return 124, f"timeout {TIMEOUT}s"


def plugins_ligados() -> list[dict]:
    r = subprocess.run(["claude", "plugin", "list", "--json"], capture_output=True,
                       text=True, timeout=TIMEOUT, stdin=subprocess.DEVNULL)
    if r.returncode != 0:
        raise RuntimeError(r.stderr.strip()[:160] or "plugin list falhou")
    return [p for p in json.loads(r.stdout) if p.get("enabled") or p.get("projectEnabled")]


def main() -> int:
    seco = "--dry-run" in sys.argv[1:]
    if not shutil.which("claude"):
        print("BLOCKED: claude CLI fora do PATH")
        return 2
    falhas = pulados = 0

    if seco:
        print("marketplaces: atualizaria todos (claude plugin marketplace update)")
    else:
        code, msg = rodar(["claude", "plugin", "marketplace", "update"])
        falhas += code != 0
        print(f"marketplaces: {'ok' if code == 0 else 'FALHOU'} {msg}")

    try:
        ligados = plugins_ligados()
    except (RuntimeError, json.JSONDecodeError, subprocess.TimeoutExpired) as e:
        print(f"plugins: FALHOU ao listar: {e}")
        ligados, falhas = [], falhas + 1
    for p in ligados:
        pid, scope, antes = p["id"], p.get("scope", "user"), p.get("version", "?")
        if scope not in SCOPES:
            print(f"plugin {pid} ({scope}): PULADO, scope que o CLI nao atualiza")
            continue
        if seco:
            print(f"plugin {pid} ({scope}, {antes}): atualizaria")
            continue
        code, msg = rodar(["claude", "plugin", "update", pid, "--scope", scope])
        falhas += code != 0
        print(f"plugin {pid} ({scope}, era {antes}): {'ok' if code == 0 else 'FALHOU'} {msg}")

    if not (SKILLS / ".git").exists():
        print(f"skills: PULADO, {SKILLS} nao e um checkout git")
        pulados += 1
    else:
        _, sujo = rodar(["git", "status", "--porcelain"], cwd=SKILLS)
        if sujo:
            print(f"skills: PULADO, arvore suja ({sujo}); commit e push antes, nunca stash")
            pulados += 1
        elif seco:
            print("skills: faria git pull --ff-only")
        else:
            code, msg = rodar(["git", "pull", "--ff-only"], cwd=SKILLS)
            falhas += code != 0
            print(f"skills: {'ok' if code == 0 else 'FALHOU'} {msg}")

    print(f"resumo: {len(ligados)} plugins ligados, {falhas} falha(s), {pulados} pulado(s)"
          f"{' (dry-run)' if seco else ''}")
    return 1 if falhas else 0


if __name__ == "__main__":
    sys.exit(main())
