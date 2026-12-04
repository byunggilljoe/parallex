on run args
	set resourcesDir to item 1 of args
	set action to item 2 of args
	set panelScript to load script (POSIX file (resourcesDir & "/Scripts/main.scpt"))
	set panelScript's panelResources to resourcesDir
	return panelScript's performHomeAction(action)
end run
