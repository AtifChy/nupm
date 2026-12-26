use std/assert
use utils/collections.nu [
    open-collections save-collections discover-collection-items
    enable-collection-item disable-collection-item
    update-collection update-all-collections sync-autoload
    prepare-collection-override sync-collection-override
    reset-collection-override diff-collection-override
]
use utils/completions.nu complete-collections
use utils/dirs.nu [ nupm-home-prompt collections-dir overrides-dir ]
use utils/installer.nu git-clone
use utils/log.nu throw-error
use utils/misc.nu resolve-git-url

# Manage script collections (such as nushell/nu_scripts)
@example "List all registered collections" { nupm collection }
@example "Add nushell/nu_scripts as a collection" { nupm collection add nushell/nu_scripts }
@example "Enable completions and aliases from a collection" { nupm collection enable nu_scripts custom-completions/cargo aliases/git }
export def main []: nothing -> table {
    list
}

# Add a git repository as a script collection (cloned once into NUPM_HOME/collections)
@example "Add nushell/nu_scripts" { nupm collection add nushell/nu_scripts }
@example "Add a collection with a custom name and branch" { nupm collection add https://github.com/nushell/nu_scripts.git --name scripts --branch main }
export def add [
    repo: string        # GitHub owner/repo shorthand, git URL, or local git repo path
    --name: string      # Custom collection name (default: repository name)
    --branch: string    # Branch or tag to clone
    --no-confirm        # Bypass interactive confirmation
]: nothing -> nothing {
    if not (nupm-home-prompt --no-confirm=$no_confirm) {
        return
    }

    let git_url = ((resolve-git-url $repo) | default $repo)
    let col_name = ($name | default ($git_url | str trim --right --char '/' | path basename | str replace --regex '\.git$' ''))

    let collections = open-collections
    if $col_name in $collections {
        throw-error "collection_already_exists" (
            $"Collection '($col_name)' already exists."
        )
    }

    let target_dir = (collections-dir --ensure | path join $col_name)
    if ($target_dir | path exists) {
        throw-error "collection_dir_exists" (
            $"Directory ($target_dir) already exists."
        )
    }

    git-clone $git_url --branch=$branch --directory=$target_dir

    let entry = {
        name: $col_name
        url: $git_url
        branch: $branch
        dir: ($target_dir | path expand)
        enabled: {}
    }

    let new_collections = ($collections | upsert $col_name $entry)
    save-collections $new_collections
    sync-autoload

    let discovered = (discover-collection-items $target_dir)
    print $"Added collection '($col_name)' from ($git_url)"
    if ($discovered | is-not-empty) {
        let summary = (
            $discovered
            | group-by category
            | items {|cat, rows| $"($cat): ($rows | length)" }
            | str join ", "
        )
        print $"Discovered items: ($summary)"
    }
}

# List registered collections or discoverable items inside a collection
@example "List all collections" { nupm collection list }
@example "List custom completions in nu_scripts" { nupm collection list nu_scripts --category custom-completions }
@example "List enabled items in nu_scripts" { nupm collection list nu_scripts --enabled }
export def list [
    collection?: string@complete-collections  # Collection name to inspect
    --category(-c): string                    # Filter items by category (e.g. aliases, custom-completions, modules)
    --enabled                                 # Show only enabled items
]: nothing -> table {
    let collections = open-collections

    if $collection == null {
        return (
            $collections
            | values
            | sort-by name
            | each {|col|
                {
                    name: $col.name
                    url: $col.url
                    branch: $col.branch
                    enabled_count: ($col.enabled | columns | length)
                }
            }
        )
    }

    if $collection not-in $collections {
        throw-error "collection_not_found" $"Collection '($collection)' is not registered."
    }

    let col = ($collections | get $collection)
    mut items = (
        discover-collection-items $col.dir
        | each {|it|
            let enabled_entry = ($col.enabled | get -o $it.item)
            {
                item: $it.item
                category: $it.category
                enabled: ($enabled_entry != null)
                autoload: (if $enabled_entry != null { $enabled_entry.autoload } else { false })
                override: (if $enabled_entry != null { $enabled_entry.override? | default false } else { false })
                manifest: $it.has_manifest
            }
        }
    )

    if $category != null {
        $items = ($items | where category == $category)
    }
    if $enabled {
        $items = ($items | where enabled == true)
    }

    $items
}

# Enable one or more items from a collection
@example "Enable cargo completions and git aliases" { nupm collection enable nu_scripts custom-completions/cargo aliases/git }
@example "Enable a completion without adding it to autoload.nu" { nupm collection enable nu_scripts custom-completions/cargo --no-autoload }
export def enable [
    collection: string@complete-collections  # Collection name
    ...items: string                         # Item paths (e.g. custom-completions/cargo) or unambiguous short names
    --no-autoload                            # Do not add enabled item to autoload.nu
    --autoload                               # Also add modules/* item to autoload.nu
]: nothing -> nothing {
    assert ($items | is-not-empty) "Specify at least one item to enable."

    $items | each {|item|
        let entry = (enable-collection-item $collection $item --no-autoload=$no_autoload --autoload=$autoload)
        let suffix = if $entry.autoload { " (autoload)" } else { "" }
        print $"Enabled ($entry.item) [($entry.kind)]($suffix)"
    } | ignore
}

# Disable one or more enabled items from a collection
@example "Disable cargo completions" { nupm collection disable nu_scripts custom-completions/cargo }
export def disable [
    collection: string@complete-collections  # Collection name
    ...items: string                         # Enabled item paths or names to disable
]: nothing -> nothing {
    assert ($items | is-not-empty) "Specify at least one item to disable."

    $items | each {|item|
        let disabled = (disable-collection-item $collection $item)
        print $"Disabled ($disabled) from collection '($collection)'"
    } | ignore
}

# Pull latest changes for one or all collections and refresh enabled items
@example "Update all collections" { nupm collection update }
@example "Update nu_scripts collection" { nupm collection update nu_scripts }
export def update [
    collection?: string@complete-collections  # Collection name (default: all collections)
]: nothing -> nothing {
    if $collection == null {
        update-all-collections
    } else {
        update-collection $collection
    }
}

# Disable all items and remove a collection repository
@example "Remove nu_scripts collection" { nupm collection remove nu_scripts }
export def remove [
    collection: string@complete-collections  # Collection name to remove
]: nothing -> nothing {
    let collections = open-collections
    if $collection not-in $collections {
        throw-error "collection_not_found" $"Collection '($collection)' is not registered."
    }

    let col = ($collections | get $collection)
    $col.enabled | columns | each {|key|
        disable-collection-item $collection $key | ignore
    } | ignore

    if ($col.dir | path exists) {
        rm --recursive --force $col.dir
    }

    let col_overrides = (overrides-dir | path join $collection)
    if ($col_overrides | path exists) {
        rm --recursive --force $col_overrides
    }

    let remaining = (open-collections | reject $collection)
    save-collections $remaining
    sync-autoload
    print $"Removed collection '($collection)'"
}

def resolve-editor [explicit?: string]: nothing -> list<string> {
    let candidate = (
        if ($explicit != null) and (not ($explicit | is-empty)) {
            $explicit
        } else if ($env.config.buffer_editor? | is-not-empty) {
            $env.config.buffer_editor
        } else if ($env.VISUAL? | is-not-empty) {
            $env.VISUAL
        } else if ($env.EDITOR? | is-not-empty) {
            $env.EDITOR
        } else {
            null
        }
    )

    if $candidate == null {
        throw-error "editor_not_found" (
            "No editor configured. Set $env.config.buffer_editor or $env.EDITOR, pass --editor <cmd>, or use --path."
        )
    }

    if ($candidate | describe | str starts-with "list") {
        let parts = ($candidate | where {|p| ($p | into string | is-not-empty) })
        if ($parts | is-empty) {
            throw-error "editor_not_found" (
                "No editor configured. Set $env.config.buffer_editor or $env.EDITOR, pass --editor <cmd>, or use --path."
            )
        }
        $parts
    } else {
        let parts = ($candidate | into string | split row ' ' | where ($it | is-not-empty))
        if ($parts | is-empty) {
            throw-error "editor_not_found" (
                "No editor configured. Set $env.config.buffer_editor or $env.EDITOR, pass --editor <cmd>, or use --path."
            )
        }
        $parts
    }
}

# Create and edit a local copy-on-edit override for a collection item
@example "Edit git aliases from nu_scripts in your editor" { nupm collection edit nu_scripts aliases/git }
@example "Create/get the local override path without opening an editor" { nupm collection edit nu_scripts aliases/git --path }
@example "Compare local override against upstream" { nupm collection edit nu_scripts aliases/git --diff }
@example "Discard local override and revert to upstream" { nupm collection edit nu_scripts aliases/git --reset }
export def edit [
    collection: string@complete-collections  # Collection name
    item: string                             # Item path or unambiguous short name
    --file: string                           # Specific file inside the item directory to open
    --editor: string                         # Editor command to use (overrides config/VISUAL/EDITOR)
    --path                                   # Create override if needed and print path without opening editor
    --diff                                   # Show diff between upstream and local override
    --reset                                  # Delete local override and revert to upstream
]: nothing -> oneof<path, string, nothing> {
    if $reset {
        let key = (reset-collection-override $collection $item)
        print $"Reset local override for ($key) in collection '($collection)'"
        return null
    }

    if $diff {
        return (diff-collection-override $collection $item)
    }

    let info = (prepare-collection-override $collection $item)
    let target = if $file != null {
        let p = ($info.override_dir | path join $file)
        assert ($p | path exists) $"File '($file)' does not exist in override directory ($info.override_dir)"
        $p
    } else if ($info.files | length) == 1 {
        $info.override_dir | path join ($info.files | first | path basename)
    } else {
        $info.override_dir
    }

    if $path {
        return $target
    }

    let editor_cmd = (resolve-editor $editor)
    ^($editor_cmd | first) ...($editor_cmd | skip 1) $target
    sync-collection-override $collection $info.item | ignore
    print $"Synced local override for ($info.item)"
    null
}
