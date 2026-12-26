use utils/collections.nu [ open-collections disable-collection-item sync-autoload ]
use utils/completions.nu complete-all-installed
use utils/dirs.nu [ module-dir script-dir ]
use utils/installed.nu [ open-installed remove-installed ]
use utils/log.nu throw-error

# Uninstall an installed package or disable an enabled collection item
@example "Uninstall an installed package" { nupm uninstall my-package }
@example "Disable an enabled collection item" { nupm uninstall custom-completions/cargo }
export def main [
    package: string@complete-all-installed  # Package name or enabled collection item to remove
]: nothing -> nothing {
    let installed = open-installed
    if $package in $installed {
        let entry = ($installed | get $package)

        match $entry.type {
            "module" => {
                let target = (module-dir | path join $package)
                if ($target | path exists) {
                    rm --recursive --force $target
                }
            },
            "script" => {
                let target = (script-dir | path join $"($package).nu")
                if ($target | path exists) {
                    rm --force $target
                }
            },
            "custom" => {
                print $"Note: custom package '($package)' removed from tracking. Remove any custom build artifacts manually if needed."
            },
            _ => {},
        }

        $entry.scripts? | default [] | each {|script|
            let target = (script-dir | path join ($script | path basename))
            if ($target | path exists) {
                rm --force $target
            }
        } | ignore

        remove-installed $package
        sync-autoload
        print $"Uninstalled package '($package)'"
        return
    }

    let collections = open-collections
    let col_match = (
        $collections
        | values
        | each {|col|
            let matched = (
                $col.enabled
                | items {|key, entry|
                    if ($key == $package) or ($entry.installed_name? == $package) {
                        $key
                    } else {
                        null
                    }
                }
                | compact
            )
            if ($matched | is-not-empty) {
                { col_name: $col.name, key: ($matched | first) }
            } else {
                null
            }
        }
        | compact
    )

    if ($col_match | is-not-empty) {
        let m = ($col_match | first)
        let disabled = (disable-collection-item $m.col_name $m.key)
        print $"Disabled ($disabled) from collection '($m.col_name)'"
        return
    }

    throw-error "package_not_installed" (
        $"Package '($package)' is not installed."
    )
}
