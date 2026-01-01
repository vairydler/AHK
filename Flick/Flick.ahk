#Requires AutoHotkey v2.0
#MaxThreadsPerHotkey 10

global ActiveModifiers := Map()

; ==============================================================================
; 1. データ構造定義
; ==============================================================================
CreateFlickMap(name, trigger, threshold, repttime, default, l, u, r, d) {
    ; 方向とキーの紐付けを明確化
    keyMap := Map(
        "U", u, "D", d, "L", l, "R", r, "Default", default
    )
    
    ; 登録時に配列であることを保証し、ループ処理を安定させる
    triggers := (trigger is Array) ? trigger : [trigger]

    return Map(
        "name",      name,
        "trigger",   triggers,
        "threshold", threshold,
        "repttime",  repttime,
        "keys",      keyMap
    )
}

GetGestureConfigs() {
    return [
		CreateFlickMap("s8",	"Numpad8",							50,	500,	"a",	"b",			"c",			"",				"2"),
		CreateFlickMap("s9",	"Numpad9",							50,	500,	"d",	"e",			"f",			"",				"3"),
		CreateFlickMap("s4",	"Numpad4",							50,	500,	"g",	"h",			"i",			"",				"4"),
		CreateFlickMap("s5",	"Numpad5",							50,	500,	"j",	"k",			"l",			"",				"5"),
		CreateFlickMap("s6",	"Numpad6",							50,	500,	"m",	"n",			"o",			"",				"6"),
		CreateFlickMap("s1",	"Numpad1",							50,	500,	"p",	"q",			"r",			"s",			"7"),
		CreateFlickMap("s2",	"Numpad2",							50,	500,	"t",	"u",			"v",			"",				"8"),
		CreateFlickMap("s3",	"Numpad3",							50,	500,	"w",	"x",			"y",			"z",			"9"),
		CreateFlickMap("m12",	["Numpad1","Numpad2"],				25,	0,		"",		"{Left}",		"{Up}",			"{Right}",		"{Down}"),
		CreateFlickMap("m12",	["Numpad1","Numpad3"],				25,	0,		"",		"{Home}",		"{Pgup}",		"{End}",		"{Pgdn}"),
		CreateFlickMap("m123",	["Numpad1","Numpad2","Numpad3"],	25,	0,		"",		"{WheelLeft}",	"{WheelUp}",	"{WheelRight}",	"{WheelDown}"),
		CreateFlickMap("m123",	["Numpad1","Numpad2","NumpadDot"],	25,	500,	"0",	"1",			"2",			"3",			"4")
    ]
}

; ==============================================================================
; 2. 初期化と登録
; ==============================================================================
global gestureList := GetGestureConfigs()

for configInList in gestureList {
    RegisterFlick(configInList)
}

RegisterFlick(c) {
    for trigger in c["trigger"] {
    	downCB(hk) {
            cleanHk := RegExReplace(hk, "(\$\*| Up$)", "")
            ActiveModifiers[cleanHk] := true
            
            ; MouseGesture側でGetActiveConfigを呼ぶため、ここではconfigを渡さない
            SetTimer(MouseGesture, -1)
        }
        
        upCB(hk) {
            cleanHk := RegExReplace(hk, "(\$\*| Up$)", "")
            if (ActiveModifiers.Has(cleanHk))
                ActiveModifiers.Delete(cleanHk)
        }

        ; Downイベント：フラグ管理とジェスチャ開始
        Hotkey("$*" . trigger, downCB )

        ; Upイベント：フラグ削除
        Hotkey("$*" . trigger . " Up", upCB )
    }
}

; ==============================================================================
; 3. メインロジック
; ==============================================================================
MouseGesture() {
    static isRunning := false
    if (isRunning) ; 二重起動防止（SetTimerによる複数起動対策）
        return
    
    isRunning := true
    MouseGetPos(&memX, &memY)
    MoveCursorToCenter()
    MouseGetPos(&startX, &startY)

    act := false
    lastKey := ""
    prevConfig := "" ; 初回判定用に空で初期化 

    while (config := GetActiveConfig()) {
        ; 設定が切り替わったかどうかの判定 
        if (prevConfig == "" || config["name"] != prevConfig["name"]) {
            ; 押し減らし（トリガーが減った時）に、前の設定のデフォルトキーを送出 
            if (prevConfig != "" && !act) {
                if (prevConfig["trigger"].Length > config["trigger"].Length && lastKey != "") {
                    Send("{Blind}" . lastKey)
                }
            }
            
            act := false
            startTime := A_TickCount
            lastKey := config["keys"]["Default"]
            prevConfig := config
            OutputDebug("Switched to: " . config["name"] . "`n")
        }

        ; 方向判定と実行
        dir := GetDirection(startX, startY, config["threshold"])
        
        if (dir != "") {
            targetKey := config["keys"][dir]
            
            ; 単発(repttime=0)または方向が変わった場合に送出
            if (config["repttime"] == 0 || lastKey != targetKey) {
                if (targetKey != "")
                    Send("{Blind}" . targetKey)
                lastKey := targetKey
            }
            
            startTime := A_TickCount
            act := true
            MouseMove(startX, startY, 0) ; 位置を戻して連続入力を可能に
        } else {
            ; 長押しリピート処理 
            if (config["repttime"] > 0 && (A_TickCount - startTime) > config["repttime"]) {
                if (lastKey != "")
                    Send("{Blind}" . lastKey)
            }
        }
        Sleep(10)
    }
    
    ; 終了時のデフォルトキー処理
    if (!act && lastKey != "") {
        Send("{Blind}" . lastKey)
    }

    MouseMove(memX, memY, 0)
    isRunning := false
}

; ==============================================================================
; 4. ヘルパー関数
; ==============================================================================
GetDirection(bx, by, threshold) {
    MouseGetPos(&endX, &endY)
    dx := endX - bx, dy := endY - by

    if (Abs(dx) < threshold && Abs(dy) < threshold)
        return ""
    
    if (Abs(dx) > Abs(dy))
        return (dx > 0) ? "R" : "L"
    else
        return (dy > 0) ? "D" : "U"
}

GetActiveConfig() {
    pressModKeys := GetActiveModifierList()
    for gesture in gestureList {
        if (IsArrayMatch(gesture["trigger"], pressModKeys))
            return gesture
    }
    return false
}

GetActiveModifierList() {
    list := []
    for key, active in ActiveModifiers {
        if (active)
            list.Push(key)
    }
    return list
}

IsArrayMatch(arr1, arr2) {
    if (arr1.Length != arr2.Length)
        return false
    
    ; 各要素の存在確認
    for item in arr1 {
        hasItem := false
        for target in arr2 {
            if (item == target) {
                hasItem := true
                break
            }
        }
        if (!hasItem)
            return false
    }
    return true
}

MoveCursorToCenter() {
    MouseMove(A_ScreenWidth // 2, A_ScreenHeight // 2, 0)
}