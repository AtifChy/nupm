use dirs.nu installed-file

export def complete-registries [] {
    $env.NUPM_REGISTRIES? | default {} | columns
}

export def complete-installed [] {
    if ('NUPM_HOME' in $env) and (installed-file | path exists) {
        open (installed-file) | columns
    } else {
        []
    }
}
