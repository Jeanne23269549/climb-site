# 阿德的環球晶之旅

登山客站在環球晶（6488）最新收盤價對應的高度。景色跟著台灣時間變化，天氣跟著當日漲跌變化，大家可以在山腳留言打氣，也可以在阿德身上貼手繪便條紙。

- `index.html`：網站本體，開頭的 `CONFIG` 可以修改設定
- `three.min.js`：Three.js（MIT 授權）
- `supabase.sql`：共享留言與便條紙的資料表與權限規則

預覽其他景色：網址後面加 `?time=night&weather=storm`。`time` 可用 dawn、day、dusk、night；`weather` 可用 clear、rain、storm。

節日裝飾依台灣日期自動出現，預覽加 `?day=xmas`。`day` 可用 xmas、newyear、lunar、dragon、moon、pumpkin。

## 阿德調整股價

1. 第一次使用：在 Supabase 的 SQL Editor 執行 `select public.set_owner_password('你的密碼');`（至少 10 個字，請不要把密碼寫進這個公開的專案）
2. 打開網址後面加 `?owner`，輸入密碼，就能調整股價和看到山頂

調整後所有人都會看到，到下一次收盤自動恢復真實股價。

## 紀錄保留

留言、愛心和便條紙存在 Supabase，不在這個專案裡，更新網站不會影響。修改 `supabase.sql` 時只能新增，不要刪除或清空 `cheers`、`cheer_hearts`、`notes`。

刪除不當便條紙：在 Supabase 的 `notes` 資料表，用網站上顯示的編號找到該列後刪除。

股價資料來自 FinMind，僅供參考，不構成投資建議。
