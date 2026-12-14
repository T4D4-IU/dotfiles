{pkgs, ...}: let
  python = "${pkgs.python3}/bin/python3";

  lumaxLaunchApp = ''
    #!${python}
    import argparse
    import datetime
    import glob
    import pathlib
    import plistlib
    import subprocess
    import sys
    import time

    LOG_PATH = pathlib.Path("/tmp/lumax-launch.log")


    def log(msg: str) -> None:
        ts = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
        line = f"[{ts}] [launch] {msg}\n"
        try:
            with LOG_PATH.open("a", encoding="utf-8") as f:
                f.write(line)
        except OSError:
            pass
        print(line, end="", file=sys.stderr)


    def resolve_app_metadata(app_arg: str):
        bundle_id = ""
        names = []
        p = pathlib.Path(app_arg)

        def add_name(val):
            if isinstance(val, str) and val and val not in names:
                names.append(val)

        if p.suffix == ".app" and p.exists():
            add_name(p.stem)
            plist_candidates = [p / "Contents/Info.plist"]
            for wp in sorted(glob.glob(str(p / "Wrapper/*.app"))):
                wpath = pathlib.Path(wp)
                add_name(wpath.stem)
                plist_candidates.append(wpath / "Info.plist")

            for plist_path in plist_candidates:
                if not plist_path.exists():
                    continue
                try:
                    with plist_path.open("rb") as f:
                        info = plistlib.load(f)
                    if not bundle_id and isinstance(info.get("CFBundleIdentifier"), str):
                        bundle_id = info["CFBundleIdentifier"]
                    for key in ("CFBundleExecutable", "CFBundleName", "CFBundleDisplayName"):
                        add_name(info.get(key))
                except Exception:
                    pass
        else:
            stem = app_arg[:-4] if app_arg.endswith(".app") else app_arg
            add_name(stem)

        return bundle_id, names


    def move_and_fullscreen(bundle_id: str, candidate_names, fullscreen: bool, timeout_sec: float) -> str:
        escaped_bid = bundle_id.replace("\\", "\\\\").replace('"', '\\"')
        escaped_names = ", ".join('"' + n.replace("\\", "\\\\").replace('"', '\\"') + '"' for n in candidate_names)
        fs_flag = "true" if fullscreen else "false"
        deadline = time.time() + timeout_sec

        script = f"""
        set targetBid to "{escaped_bid}"
        set targetNames to {{{escaped_names}}}
        set useFullscreen to {fs_flag}

        tell application "System Events"
            set targetProc to missing value
            if targetBid is not "" then
                if exists (first application process whose bundle identifier is targetBid) then
                    set targetProc to first application process whose bundle identifier is targetBid
                end if
            end if
            if targetProc is missing value then
                repeat with n in targetNames
                    if exists (first application process whose name is (contents of n)) then
                        set targetProc to first application process whose name is (contents of n)
                        exit repeat
                    end if
                end repeat
            end if

            if targetProc is missing value then
                return "no_process"
            end if

            set frontmost of targetProc to true
            if (count of windows of targetProc) is 0 then
                return "no_window"
            end if

            set w to front window of targetProc
            set alreadyFS to false
            try
                set alreadyFS to (value of attribute "AXFullScreen" of w)
            end try

            set wx to 0
            try
                set pos to position of w
                set wx to item 1 of pos
            end try

            -- If already fullscreen on another display (not near main/virtual origin x=0), exit FS first to move it
            if alreadyFS is true and (wx < -20 or wx > 20) then
                try
                    set value of attribute "AXFullScreen" of w to false
                    delay 0.6
                    set alreadyFS to false
                end try
            end if

            if alreadyFS is not true then
                -- Move window onto the main (Lumax virtual) display at (0, 25) before entering fullscreen
                try
                    set position of w to {{0, 25}}
                    delay 0.15
                end try
            end if

            if useFullscreen then
                if alreadyFS is true then
                    return "ok_already_fullscreen_on_virtual"
                end if
                try
                    set value of attribute "AXFullScreen" of w to true
                    return "ok_moved_and_fullscreen"
                on error errMsg
                    return "ax_error:" & errMsg
                end try
            end if
            return "ok_moved"
        end tell
        """

        while time.time() < deadline:
            try:
                res = subprocess.run(
                    ["osascript", "-e", script],
                    capture_output=True,
                    text=True,
                    timeout=5,
                )
            except subprocess.TimeoutExpired:
                log("osascript timed out (5s); aborting window placement.")
                return "osascript_timeout"

            out = res.stdout.strip()
            if res.returncode == 0 and out.startswith("ok"):
                return out
            if res.returncode != 0:
                log(f"osascript error: {res.stderr.strip()}")
                return "error"
            if out.startswith("ax_error:"):
                log(f"AXFullScreen failed: {out}")
                return out
            time.sleep(0.2)

        return "timed_out"


    def main() -> int:
        parser = argparse.ArgumentParser(
            description="Launch a macOS or iOS-wrapper app on Lumax's virtual display and enter fullscreen."
        )
        parser.add_argument(
            "--no-fullscreen",
            action="store_true",
            help="Move to virtual display without toggling native macOS fullscreen.",
        )
        parser.add_argument(
            "--timeout",
            type=float,
            default=15.0,
            help="Seconds to wait for the application window to appear.",
        )
        parser.add_argument("app", help="Application name or path to .app bundle")
        parser.add_argument("app_args", nargs=argparse.REMAINDER, help="Optional arguments for the app")
        args = parser.parse_args()

        open_cmd = ["open", "-a", args.app]
        if args.app_args:
            open_cmd.append("--args")
            open_cmd.extend(args.app_args)

        log(f"Launching: {' '.join(open_cmd)}")
        res = subprocess.run(open_cmd, capture_output=True, text=True, timeout=15)
        if res.returncode != 0:
            log(f"open failed: {res.stderr.strip()}")
            return res.returncode

        bundle_id, candidates = resolve_app_metadata(args.app)
        log(f"Resolved bundle_id='{bundle_id}' candidates={candidates} fullscreen={not args.no_fullscreen}")
        result = move_and_fullscreen(bundle_id, candidates, not args.no_fullscreen, args.timeout)
        log(f"Result: {result}")
        return 0


    if __name__ == "__main__":
        sys.exit(main())
  '';

  lumaxQuitApp = ''
    #!${python}
    import argparse
    import datetime
    import glob
    import os
    import pathlib
    import plistlib
    import signal
    import subprocess
    import sys
    import time

    LOG_PATH = pathlib.Path("/tmp/lumax-launch.log")


    def log(msg: str) -> None:
        ts = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
        line = f"[{ts}] [quit] {msg}\n"
        try:
            with LOG_PATH.open("a", encoding="utf-8") as f:
                f.write(line)
        except OSError:
            pass
        print(line, end="", file=sys.stderr)


    def resolve_app_metadata(app_arg: str):
        bundle_id = ""
        names = []
        exec_hints = []
        p = pathlib.Path(app_arg)

        def add_unique(lst, val):
            if isinstance(val, str) and val and val not in lst:
                lst.append(val)

        if p.suffix == ".app" and p.exists():
            add_unique(names, p.stem)
            add_unique(exec_hints, str(p))
            plist_candidates = [p / "Contents/Info.plist"]
            for wp in sorted(glob.glob(str(p / "Wrapper/*.app"))):
                wpath = pathlib.Path(wp)
                add_unique(names, wpath.stem)
                add_unique(exec_hints, str(wpath))
                plist_candidates.append(wpath / "Info.plist")

            for plist_path in plist_candidates:
                if not plist_path.exists():
                    continue
                try:
                    with plist_path.open("rb") as f:
                        info = plistlib.load(f)
                    if not bundle_id and isinstance(info.get("CFBundleIdentifier"), str):
                        bundle_id = info["CFBundleIdentifier"]
                    for key in ("CFBundleExecutable", "CFBundleName", "CFBundleDisplayName"):
                        add_unique(names, info.get(key))
                except Exception:
                    pass
        else:
            stem = app_arg[:-4] if app_arg.endswith(".app") else app_arg
            add_unique(names, stem)

        return bundle_id, names, exec_hints


    def find_pids(bundle_id: str, candidate_names):
        escaped_bid = bundle_id.replace("\\", "\\\\").replace('"', '\\"')
        escaped_names = ", ".join('"' + n.replace("\\", "\\\\").replace('"', '\\"') + '"' for n in candidate_names)
        script = f"""
        set targetBid to "{escaped_bid}"
        set targetNames to {{{escaped_names}}}
        set pids to {{}}
        tell application "System Events"
            if targetBid is not "" then
                repeat with p in (every application process whose bundle identifier is targetBid)
                    set end of pids to (unix id of p)
                end repeat
            end if
            if (count of pids) is 0 then
                repeat with n in targetNames
                    repeat with p in (every application process whose name is (contents of n))
                        set end of pids to (unix id of p)
                    end repeat
                end repeat
            end if
        end tell
        set AppleScript's text item delimiters to ","
        return pids as text
        """
        try:
            res = subprocess.run(["osascript", "-e", script], capture_output=True, text=True, timeout=5)
        except subprocess.TimeoutExpired:
            return []
        if res.returncode != 0:
            return []
        out = res.stdout.strip()
        if not out:
            return []
        pids = []
        for tok in out.split(","):
            tok = tok.strip()
            if tok.isdigit():
                pids.append(int(tok))
        return pids


    def request_graceful_quit(bundle_id: str, candidate_names) -> None:
        if bundle_id:
            escaped_bid = bundle_id.replace("\\", "\\\\").replace('"', '\\"')
            cmd = ["osascript", "-e", f'tell application id "{escaped_bid}" to quit']
        elif candidate_names:
            escaped_name = candidate_names[0].replace("\\", "\\\\").replace('"', '\\"')
            cmd = ["osascript", "-e", f'tell application "{escaped_name}" to quit']
        else:
            return

        try:
            res = subprocess.run(cmd, capture_output=True, text=True, timeout=5)
            log(f"Graceful quit rc={res.returncode} stderr='{res.stderr.strip()}'")
        except subprocess.TimeoutExpired:
            log("Graceful quit timed out (5s).")


    def main() -> int:
        parser = argparse.ArgumentParser(
            description="Gracefully quit a macOS or iOS-wrapper app (with optional SIGTERM fallback)."
        )
        parser.add_argument(
            "--force",
            action="store_true",
            help="Send SIGTERM if the app is still running after graceful quit.",
        )
        parser.add_argument("app", help="Application name or path to .app bundle")
        args = parser.parse_args()

        bundle_id, names, exec_hints = resolve_app_metadata(args.app)
        log(f"Quitting app='{args.app}' bundle_id='{bundle_id}' names={names} force={args.force}")

        request_graceful_quit(bundle_id, names)
        if not args.force:
            return 0

        time.sleep(1.5)
        pids = find_pids(bundle_id, names)
        if pids:
            log(f"App still running (pids={pids}); sending SIGTERM...")
            for pid in pids:
                try:
                    os.kill(pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass
                except PermissionError as e:
                    log(f"PermissionError killing pid {pid}: {e}")
            return 0

        # Fallback: check executable path in case process wasn't visible to System Events
        for hint in exec_hints:
            res = subprocess.run(["pgrep", "-f", hint], capture_output=True, text=True, timeout=5)
            if res.returncode == 0:
                my_pid = os.getpid()
                for line in res.stdout.splitlines():
                    if line.strip().isdigit():
                        pid = int(line.strip())
                        if pid != my_pid:
                            log(f"Fallback SIGTERM to pid={pid} matching '{hint}'")
                            try:
                                os.kill(pid, signal.SIGTERM)
                            except OSError:
                                pass
        return 0


    if __name__ == "__main__":
        sys.exit(main())
  '';
in {
  home.file = {
    ".local/bin/lumax-launch-app" = {
      text = lumaxLaunchApp;
      executable = true;
    };
    ".local/bin/lumax-quit-app" = {
      text = lumaxQuitApp;
      executable = true;
    };
  };
}
