# 阿德的環球晶之旅

登山客站在環球晶（6488）最新收盤價對應的高度。景色跟著台灣時間變化，天氣跟著當日漲跌變化，大家可以在山腳留言打氣，也可以在阿德身上貼手繪便條紙。

- `index.html`：網站本體，開頭的 `CONFIG` 可以修改設定
- `three.min.js`：Three.js（MIT 授權）
- `supabase.sql`：共享留言與便條紙的資料表與權限規則

預覽其他景色：網址後面加 `?time=night&weather=storm`。`time` 可用 dawn、day、dusk、night；`weather` 可用 clear、rain、storm。

刪除不當便條紙：在 Supabase 的 `notes` 資料表，用網站上顯示的編號找到該列後刪除。

股價資料來自 FinMind，僅供參考，不構成投資建議。
