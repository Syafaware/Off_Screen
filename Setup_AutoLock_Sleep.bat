Unregister-ScheduledTask -TaskName 'AutoLock_On_Sleep_Hibernate' -Confirm:$false -ErrorAction SilentlyContinue
powercfg /SETACVALUEINDEX SCHEME_CURRENT SUB_NONE CONSOLELOCK 1
powercfg /SETDCVALUEINDEX SCHEME_CURRENT SUB_NONE CONSOLELOCK 1
powercfg /SETACTIVE SCHEME_CURRENT