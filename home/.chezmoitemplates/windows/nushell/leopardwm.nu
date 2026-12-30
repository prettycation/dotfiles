# Compare physical keys without changing the spelling shown in the guide.
def chord-id [chord: string] {
    let aliases = {
        CONTROL: CTRL, LALT: ALT, SUPER: WIN, META: WIN, PGUP: PAGEUP, PGDN: PAGEDOWN
        RETURN: ENTER, ESC: ESCAPE, MINUS: "-", EQUALS: "=", PLUS: "=", COMMA: ","
        PERIOD: ".", BRACKET_LEFT: "[", BRACKET_RIGHT: "]", SEMICOLON: ";", SLASH: "/"
        BACKTICK: "`", BACKSLASH: "\\", APOSTROPHE: "'"
        NUMPADPLUS: NUMPADADD, "NUMPAD-": NUMPADSUBTRACT, NUMPADMINUS: NUMPADSUBTRACT
        "NUMPAD*": NUMPADMULTIPLY, NUMPADSTAR: NUMPADMULTIPLY, "NUMPAD/": NUMPADDIVIDE
        NUMPADSLASH: NUMPADDIVIDE, "NUMPAD.": NUMPADDECIMAL, NUMPADDOT: NUMPADDECIMAL
    }
    let parts = $chord | str uppercase | split row '+' | each {|part|
        let name = $part | str trim
        $aliases | get -o $name | default $name
    }
    let mods = $parts | drop | uniq | sort
    $mods | append ($parts | last) | str join '+'
}

def action-id [id: string] {
    match $id {
        resize_grow => "cycle_width_up"
        resize_shrink => "cycle_width_down"
        _ => $id
    }
}

# Most labels are the action id with spaces. Keep the more descriptive names.
def label [id: string] {
    let names = {
        focus_next: "Focus next window"
        focus_prev: "Focus previous window"
        focus_start: "Focus start of strip"
        focus_end: "Focus end of strip"
        switch_focus_floating_tiling: "Switch focus between floating and tiled"
        focus_floating: "Focus floating window"
        focus_tiling: "Focus tiled window"
        focus_row_up: "Focus row above"
        focus_row_down: "Focus row below"
        move_window_to_row_up: "Move window to row above"
        move_window_to_row_down: "Move window to row below"
        scroll_left: "Scroll viewport left by 100 px"
        scroll_right: "Scroll viewport right by 100 px"
        nudge_left: "Nudge window left"
        nudge_right: "Nudge window right"
        float: "Float window"
        tile: "Tile window"
        toggle_tabbed: "Toggle tabbed column"
        scratchpad_toggle: "Toggle scratchpad"
        scratchpad_stash: "Stash to scratchpad"
        toggle_new_window_placement: "Toggle new-window placement (new column / in column)"
        toggle_ignore: "Toggle ignore for the foreground window"
        reload: "Reload config"
        panic_revert: "Emergency restore"
        workspace_prev: "Previous workspace"
        workspace_next: "Next workspace"
        workspace_last: "Last workspace"
        move_to_workspace_prev: "Move window to previous workspace"
        move_to_workspace_next: "Move window to next workspace"
    }
    $names | get -o $id | default (
        $id | str replace -r '^switch_workspace_' 'Workspace '
            | str replace -r '^move_to_workspace_([0-9]+)$' 'Move to Workspace $1'
            | str replace --all '_' ' ' | str capitalize
    )
}

def bindings [keys: record] {
    $keys | reject -o disabled scroll_modifier | transpose key id
        | where id not-in [width_third width_half width_two_thirds]
        | each {|b| {key: $b.key, chord: (chord-id $b.key), id: (action-id $b.id)} }
}

# Mirror Config::merge_default_hotkeys. Disabled only suppresses implicit
# bindings. Never discard a second explicit key for the same action.
def native-rows [config: path, defaults: path] {
    let keys = (open --raw $config | from toml).hotkeys? | default {}
    let builtin = open --raw $defaults | from toml | get hotkeys
    let disabled = $keys.disabled? | default [] | each {|id|
        let canonical = action-id ($id | str lowercase | str replace --all "-" "_")
        if $canonical in [cycle_width_up cycle_width_down] { $canonical } else { $id }
    }
    let explicit = bindings $keys | sort-by key
    let bound = $explicit | each {|b| $b.id }
    let occupied = $explicit | each {|b| $b.chord }
    let implicit = bindings $builtin | where {|b|
        $b.id not-in $bound and $b.id not-in $disabled and $b.chord not-in $occupied
    }
    $explicit | append $implicit | uniq-by chord | each {|b| [$b.key (label $b.id) ""] }
}

def ahk-chord [hotkey: string] {
    let mods = { "!": Alt, "^": Ctrl, "+": Shift, "#": Win }
    let names = {
        SC035: "/", SC029: "~", WheelUp: 滚轮, WheelDown: 滚轮
        XButton1: 鼠标侧键, XButton2: 鼠标侧键, MButton: 鼠标中键
    }
    let parts = $hotkey | parse -r '^(?<mods>[!^+#]*)(?<key>.+)$' | first
    let key = $names | get -o $parts.key | default ($parts.key | str capitalize)
    $parts.mods | split chars | each {|m| $mods | get $m } | append $key | str join "+"
}

# Read only the annotated hotkey headers, never execute the helper.
def helper-rows [file: path] {
    if not ($file | path exists) { return [] }
    let source = open --raw $file
    let groups = $source | parse -r '(?m)^; @guide (?<text>[^\r\n]+)\r?\n(?<keys>(?:^[^\s;:]+::[^\r\n]*(?:\r?\n|$))+)'
    let annotations = $source | lines | where {|line| $line | str starts-with "; @guide " }
    if ($groups | length) != ($annotations | length) or ($groups | is-empty) {
        error make {msg: $"Expected a hotkey after each @guide in ($file)"}
    }
    let headers = $source | lines | where {|line| $line =~ '^[^\s;:]+::' }
    if ($groups.keys | str join (char nl) | lines | compact --empty) != $headers {
        error make {msg: $"Missing @guide for a hotkey in ($file)"}
    }
    let rows = $groups | each {|group|
        let keys = $group.keys | lines | each {|line| ahk-chord ($line | split row "::" | first) }
        let desc = $group.text | split row " | "
        [($keys | uniq | str join " / ") $desc.0 ($desc.1? | default "")]
    }
    let external = $source | lines | where {|line| $line | str starts-with "; @external " }
        | each {|line| $line | str replace "; @external " "" | split row " | " }
    $rows | append $external
}

export def leopard-rows [config: path, defaults: path] {
    let helper = $config | path dirname | path join shortcuts.ahk
    helper-rows $helper | append (native-rows $config $defaults)
}
