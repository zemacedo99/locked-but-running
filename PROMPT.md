# Prompts for Claude Code

Paste one of these into Claude Code on the Windows PC you want to set up.

## A. Use this repo's scripts

```text
Set up https://github.com/zemacedo99/locked-but-running on this PC so my AI tasks keep
running while Windows is locked.

1. Clone it into a folder of my choice (ask me) and read setup.ps1 and lock-test.ps1
   before running anything.
2. Run `.\setup.ps1 -Diagnose` and explain the result: does this PC use Modern Standby,
   and do any Claude Code stalls line up with sleep periods?
3. Ask me which preset I want: PluggedIn (recommended), Desk (also lid closed while
   plugged in) or Anywhere (also lid closed on battery). Explain the trade-offs.
   Then run `.\setup.ps1 -Preset <choice>` and show `.\setup.ps1 -Status`.
4. Start `.\lock-test.ps1 -Minutes 25` in a terminal I can see. Tell me to plug in the
   charger and press Win+L. When I'm back, read the log and report PASS/FAIL with evidence.
5. Tell me how to undo it: `.\setup.ps1 -Restore`.

Don't bypass managed policies or turn off any security feature. Don't claim success
unless the lock test passed.
```

## B. Do it by hand, without the scripts

```text
Investigate why Claude Code and my other AI tasks stop progressing when I lock this
Windows laptop, and fix it so they keep running while locked with the screen off.

Tell apart screen lock, display timeout, sleep, hibernation and Modern Standby. Local
processes can't run during real sleep or hibernation, so keep the laptop awake while
locked when it's plugged in. If I need work to continue during real sleep, explain
remote options without setting them up.

1. Diagnose before changing anything:
   - Check the Windows version, `powercfg /a`, the active plan, plugged-in and battery
     timeouts, the unattended sleep timeout, the lid-close action and Kernel-Power
     events 506/507 (Modern Standby enter/exit, including SleepEntered and the reason).
   - Find out how my AI tools run (desktop app, terminal, VS Code, WSL, browser, remote).
   - Compare the times my tasks stalled (for example gaps in
     ~/.claude/projects/**/*.jsonl) with the sleep periods. Rule out network loss,
     permission prompts and long tool runs. Don't assume locking is the cause.
2. Apply the smallest reversible fix. Usually that's:
     powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP STANDBYIDLE 0
     powercfg /setactive SCHEME_CURRENT
   Record the original values first and give me exact rollback commands. Keep the lock
   screen, sign-in, battery settings and lid behaviour unless I agree to change them
   (the lid setting is SUB_BUTTONS LIDACTION, 0 = Do nothing, 1 = Sleep).
   Don't bypass managed policies.
3. Verify: write a script that logs a timestamped tick every 20 s, checks the network and
   makes a real `claude -p` call every 2 minutes. Ask me to press Win+L for longer than
   the old sleep timeout. Then confirm from the log and from events 506/507 that work
   continued and Windows never slept. Say clearly what wasn't tested.

Finish with the cause and evidence, the settings changed, the test results, how to roll
back, and what happens when plugged in, on battery, with the lid closed, and during real
sleep.
```
