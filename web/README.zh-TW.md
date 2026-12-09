# Gloamux 網站

[English](README.md) · [繁體中文](README.zh-TW.md)

[gloamux.gloamkit.net](https://gloamux.gloamkit.net/) 的靜態產品網站，英文位於 `/`，繁體中文位於 `/zh-tw/`。產品下載由 GitHub Releases 提供。

## 來源與產生方式

- `scripts/build-site.py` 從 `PAGES` 產生雙語頁面、`sitemap.xml` 與 `llms.txt`；請修改來源，不要只修改產生的 HTML。
- `scripts/head.js` 嵌入雙語頁面 CSS 之前，還原主題及已存語系。保留同步啟動方式，不增加首屏網路相依。
- `public/site.js` 處理主題控制、導覽、功能分頁及終端示範；`public/motion.js` 提供暮色背景、配色與互動終端。
- `public/style.css` 提供響應式排版、明暗外觀及減少動態效果。`public/` 是靜態部署根目錄，開發工具不會放入其中。

於 `web/` 執行：

```sh
python3 scripts/build-site.py
python3 -m http.server 8311 --bind 127.0.0.1 --directory public
```

預覽 `/` 與 `/zh-tw/`，檢查主題／語系選擇、鍵盤導覽、功能分頁、終端輸入、窄螢幕及減少動態效果。

## JavaScript 程式風格

採用 [Airbnb JavaScript Style Guide](https://github.com/airbnb/javascript)，專案例外明列於 `eslint.config.mjs`：保留傳統瀏覽器 script／IIFE、可提升的函式宣告、DOM 參數屬性更新及繪圖迴圈。不需要 React、打包器或瀏覽器執行期套件。

固定開發用 ESLint／Prettier 版本並保留相依鎖定檔，讓檢查可重現。明列的規則衍生自 Airbnb，不代表自動涵蓋每項上游規範，也未使用不相容的舊 airbnb-base preset。

```sh
npm ci --ignore-scripts
npm run format
npm run lint
python3 scripts/build-site.py
```

調整 head.js 或公開腳本後請重新產生頁面，保持內嵌來源與快取參照一致。確認再次產生／排版不會改動內容，行為修改與排版整理分開處理。

## Metadata 與內容

canonical、雙向語系對應、metadata、分享預覽、JSON-LD 及可見 FAQ 應一致，`x-default` 指向英文。產品能力、支援平台、授權與價格應符合根目錄 README 和產品文件。「目前免費試用」不承諾永久免費更新，也不表示採用開源授權。

下載使用 GitHub 穩定的最新版連結，網站刻意不顯示目前 App 版本。具備 metadata 檔案不代表已完成 Search Console 驗證、索引、排名或 AI 引用。

## 版本管理與主機

網站來源與公開素材可納入 Git 追蹤；`node_modules`、快取、本機部署／操作腳本與主機／帳戶紀錄仍由 `.gitignore` 排除。特定機器的部署說明及已停止的 AWS 實驗保留為本機操作資料，不屬於可攜網站來源。

以選定的靜態 HTTPS 主機提供 `public/` 內容。正式環境目前使用 Nginx 與 Cloudflare Tunnel，本機產生頁面不會部署。收到部署要求後再執行，並驗證實際對外頁面及素材。
