use dirs.nu [ installed-file collections-file ]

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

export def complete-collections [] {
    if ('NUPM_HOME' in $env) and (collections-file | path exists) {
        open (collections-file) | columns
    } else {
        []
    }
}

export def complete-all-installed [] {
    let pkgs = complete-installed
    let col_items = if ('NUPM_HOME' in $env) and (collections-file | path exists) {
        let cols = (open (collections-file))
        $cols
        | values
        | each {|col|
            $col.enabled
            | items {|key, entry|
                if $entry.installed_name != null {
                    [$key $entry.installed_name]
                } else {
                    [$key]
                }
            }
            | flatten
        }
        | flatten
    } else {
        []
    }

    $pkgs | append $col_items | uniq | sort
}
