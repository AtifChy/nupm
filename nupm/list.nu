use utils/collections.nu open-collections
use utils/installed.nu open-installed

# List installed packages and enabled collection items
@example "List all installed packages and enabled collection items" { nupm list }
@example "List only enabled collection items" { nupm list --collections }
export def main [
    --collections  # Show only enabled collection items
]: nothing -> table {
    let pkg_rows = if $collections {
        []
    } else {
        open-installed
        | values
        | sort-by name
        | each {|entry|
            {
                name: $entry.name
                version: $entry.version
                type: $entry.type
                source: $entry.source
                autoload: ($entry.autoload? | default false)
            }
        }
    }

    let col_rows = (
        open-collections
        | values
        | sort-by name
        | each {|col|
            $col.enabled
            | items {|item_key, entry|
                {
                    name: $item_key
                    version: ($col.branch | default "HEAD")
                    type: $entry.kind
                    source: $"collection:($col.name)"
                    autoload: $entry.autoload
                }
            }
        }
        | flatten
        | sort-by name
    )

    $pkg_rows | append $col_rows
}
