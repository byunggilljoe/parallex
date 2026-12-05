#!/bin/sh
# Exercise the same loaded applet and resource path used by Parallex Home.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
resources="$stage/Mac user's Home"
mkdir -p "$resources"
osacompile -o "$stage/main.scpt" "$root/src/App.applescript"
cat > "$resources/utm-action.applescript" <<'APPLESCRIPT'
on run args
	return (item 1 of args) & "|" & (item 2 of args)
end run
APPLESCRIPT
osascript - "$stage/main.scpt" "$resources" <<'APPLESCRIPT'
on run args
	set compiledApp to load script (POSIX file (item 1 of args))
	set compiledApp's panelResources to item 2 of args
	repeat with actionName in {"show", "minimize", "guest-tools"}
		set actual to compiledApp's performUTMAction(contents of actionName, "VM's test id")
		if actual is not ((contents of actionName) & "|VM's test id") then error "Incorrect UTM action arguments"
	end repeat
	return "Home applet ran all three UTM actions with the original arguments."
end run
APPLESCRIPT
