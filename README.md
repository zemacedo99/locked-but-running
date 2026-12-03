# locked-but-running

Let your AI keep working while your Windows PC is locked or the lid is closed.

Lock your laptop with Win+L, walk away, and Claude Code, Codex or any long-running agent keeps going. Locking doesn't stop it. Windows going to **sleep** does, a few minutes after you leave. This repo turns that sleep off only where you choose, and you can undo it in one step.

## Quick start

```powershell
git clone https://github.com/zemacedo99/locked-but-running
cd locked-but-running
powershell -ExecutionPolicy Bypass -File .\setup.ps1
```

```
  1  Diagnose: why did my AI stop?           (read-only)
  2  Plugged in: keep running while locked     (recommended)
  3  Desk: 2 + keep running with the lid closed while plugged in
  4  Anywhere: 3 + keep running with the lid closed on battery
  5  Custom: pick each setting
  6  Run the lock test
  7  Restore original settings
```

No admin rights needed on a standard install.

## What each option changes

| Option | Idle sleep when plugged in | Lid closed, plugged in | Lid closed, on battery |
|---|---|---|---|
| Plugged in | Never | unchanged | unchanged |
| Desk | Never | Do nothing | unchanged |
| Anywhere | Never | Do nothing | Do nothing |

These are never changed: the lock screen and its password, the screen turning off, and sleep after idle on battery.

## Prove it works

```powershell
.\lock-test.ps1 -Minutes 25
```

Press **Win+L** and leave the PC alone. Every 20 seconds the test logs a tick and checks the network, and every 2 minutes it makes a real `claude -p` call if the Claude CLI is installed. At the end it reads the Windows power log and prints **PASS** only if nothing stalled and Windows never slept.

## Undo

```powershell
.\setup.ps1 -Restore
```

Your original values are saved to `%LOCALAPPDATA%\locked-but-running\` before the first change.

## Without the menu

```powershell
.\setup.ps1 -Diagnose            # report only, changes nothing
.\setup.ps1 -Preset PluggedIn    # or Desk, Anywhere
.\setup.ps1 -Status
.\setup.ps1 -Restore
```

## Good to know

- **Lock, screen off and sleep are different.** Locking and turning the screen off don't stop anything. On Modern Standby laptops, *sleep* freezes desktop apps and can drop Wi-Fi. That's when your agent stops.
- **Real sleep or hibernation always stops local work.** To keep going then, run the agent somewhere else: a cloud session, a remote dev box or a VM.
- **Closing the lid doesn't lock the PC.** Press Win+L first.
- **With "Anywhere", a closed laptop can keep running in a bag.** That means heat and battery drain. Use Start > Power > Sleep before you pack it.
- **Work PCs:** if your organisation manages power settings, a change may not stick. The script tells you when it sees such a policy.

## Let Claude do it

Paste one of the prompts from [PROMPT.md](PROMPT.md) into Claude Code. It runs the scripts, or does the whole investigation by hand on PCs where you can't use them.

## License

MIT
