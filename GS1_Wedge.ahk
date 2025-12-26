#Requires AutoHotkey v2.0
#SingleInstance Force

; ==============================================================================
; GS1 Barcode Input Helper (GS1 Wedge)
; ==============================================================================
; 概要:
; バーコードスキャナからの高速入力を検知・バッファリングし、
; GS1コード(15桁以上)の場合にGTIN(14桁)を抽出して一括入力します。
; 手入力(ゆっくりとした入力)はそのまま通過させます。
;
; 仕様:
; - 数字キー(0-9)とEnterを監視
; - キー入力間隔が閾値(Default: 50ms)未満ならスキャナとみなしてバッファリング
; - Enterが押されるか、タイムアウトしたら確定
; - 15文字以上の場合は整形 (先頭2文字除去、続く14文字抽出)
; ==============================================================================

; 設定
global TIMEOUT_MS := 50  ; スキャナ判定の閾値(ミリ秒)。これより速ければスキャナとみなす。

; 状態管理
global ScanBuffer := ""
global LastKeyTime := 0
global TimerActive := false
global IsActive := true ; ツールが有効かどうか

; 入力フックの作成
; L0: 長さ制限なし, V: 入力を隠す(Visible=False相当だが、AHK v2のInputHookはデフォルトで隠蔽しない。
; しかし、NotifyNonText=false, Visible=falseにすると隠れる。
; ここでは、特定のキーだけをSuppressしたいので、Visible=trueにしてKeyOptでSuppressする。
ih := InputHook("V") 

; 0-9 と Enter を監視対象にする
Loop 10 {
    ih.KeyOpt(String(A_Index-1), "NS") ; N: Notify, S: Suppress (隠す)
}
ih.KeyOpt("{Enter}", "NS")
ih.KeyOpt("{Numpad0}", "NS")
ih.KeyOpt("{Numpad1}", "NS")
ih.KeyOpt("{Numpad2}", "NS")
ih.KeyOpt("{Numpad3}", "NS")
ih.KeyOpt("{Numpad4}", "NS")
ih.KeyOpt("{Numpad5}", "NS")
ih.KeyOpt("{Numpad6}", "NS")
ih.KeyOpt("{Numpad7}", "NS")
ih.KeyOpt("{Numpad8}", "NS")
ih.KeyOpt("{Numpad9}", "NS")
ih.KeyOpt("{NumpadEnter}", "NS")

; コールバック設定
ih.OnKeyDown := OnKeyDown
ih.MinSendLevel := 1 ; 自分の送信したキー(Level 0)をフックしないようにする (無限ループ防止)
ih.Start()

; ------------------------------------------------------------------------------
; キー押下時の処理
; ------------------------------------------------------------------------------
OnKeyDown(ih, vk, sc) {
    global ScanBuffer, LastKeyTime, TimerActive
    
    keyName := GetKeyName(Format("vk{:x}sc{:x}", vk, sc))
    
    ; 数字の正規化 (テンキー対応)
    char := ""
    if (RegExMatch(keyName, "^Numpad(\d)$", &match)) {
        char := match[1]
    } else if (RegExMatch(keyName, "^\d$")) {
        char := keyName
    } else if (keyName = "Enter" || keyName = "NumpadEnter") {
        char := "{Enter}"
    } else {
        ; 想定外のキー(通常はHook設定で来ないはずだが念のため)
        Send("{" keyName "}")
        return
    }

    ; Enterの場合の処理
    if (char == "{Enter}") {
        SetTimer(ProcessBuffer, 0) ; タイマー停止
        if (ScanBuffer == "") {
            ; バッファが空ならただのEnter
            Send("{Enter}")
        } else {
            ; バッファがあるなら処理して出力
            OutputResult(ScanBuffer)
            ScanBuffer := ""
        }
        return
    }

    ; 数字の場合の処理
    CurrentTime := A_TickCount
    TimeDiff := CurrentTime - LastKeyTime
    LastKeyTime := CurrentTime

    ; バッファに追加
    ScanBuffer .= char
    
    ; タイマーリセット (入力が途切れたら手入力とみなして吐き出す)
    SetTimer(ProcessBuffer, -TIMEOUT_MS)
}

; ------------------------------------------------------------------------------
; バッファ処理 (タイムアウト or Enter)
; ------------------------------------------------------------------------------
ProcessBuffer() {
    global ScanBuffer
    if (ScanBuffer == "")
        return

    ; ここに来る＝タイムアウト＝手入力の可能性が高い
    ; そのまま出力する
    SendInput("{Raw}" ScanBuffer)
    ScanBuffer := ""
}

; ------------------------------------------------------------------------------
; 結果の出力 (整形ロジック)
; ------------------------------------------------------------------------------
OutputResult(text) {
    ; 整形ロジック
    ; パターン1: 15文字以上 (GS1) -> 3文字目から14文字分
    ; パターン2: 14文字以下 -> そのまま
    
    finalText := text
    
    if (StrLen(text) >= 15) {
        ; 例: 011498708012501017...
        ; SubStr(text, 3, 14) -> 14987080125010
        finalText := SubStr(text, 3, 14)
    }
    
    ; 一括送信
    SendInput("{Raw}" finalText)
    Send("{Enter}")
}

; ------------------------------------------------------------------------------
; ホットキー: Ctrl + F12 で一時停止/再開
; ------------------------------------------------------------------------------
^F12:: {
    global IsActive, ih
    IsActive := !IsActive
    
    if (IsActive) {
        ih.Start()
        ToolTip("GS1 Wedge: ON")
        SetTimer(() => ToolTip(), -1000) ; 1秒後に消す
    } else {
        ih.Stop()
        ToolTip("GS1 Wedge: OFF (Paused)")
        SetTimer(() => ToolTip(), -1000)
    }
}
