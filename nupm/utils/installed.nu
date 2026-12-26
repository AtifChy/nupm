# Utilities for tracking installed packages in $env.NUPM_HOME/installed.nuon

use dirs.nu installed-file

export def open-installed []: nothing -> record {
    let path = installed-file
    if ($path | path exists) {
        open $path
    } else {
        {}
    }
}

export def save-installed [installed: record]: nothing -> nothing {
    $installed | to nuon | save --raw --force (installed-file)
}

export def record-installed [
    pkg: record
    --source: string
    --url: string
    --branch: string
    --path: path
    --registry: string
    --autoload
]: nothing -> nothing {
    let entry = {
        name: $pkg.name
        version: $pkg.version
        type: $pkg.type
        source: $source
        url: $url
        branch: $branch
        path: (if $path != null { $path | path expand } else { null })
        registry: $registry
        scripts: ($pkg.scripts? | default [])
        autoload: $autoload
    }

    let installed = (open-installed | upsert $pkg.name $entry)
    save-installed $installed
}

export def remove-installed [name: string]: nothing -> nothing {
    let installed = (open-installed | reject -o $name)
    save-installed $installed
}
