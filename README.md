# 東風破 /plum/

[中州韻輸入法引擎（Rime）](https://rime.im) 的配置管理器與輸入方案名錄，由 [rime-cli](https://github.com/lotem/rime-cli)（`rime-plum`）驅動，一鍵安裝、編譯與部署輸入方案。

*Rime configuration manager and input schema catalog, powered by [rime-cli](https://github.com/lotem/rime-cli).*

> **文檔導覽**：[配方指南（Wiki）](https://github.com/rime/home/wiki/Recipes) · [官網配方頁（rime.im/recipes）](https://rime.im/recipes/) · [`rime-cli` 格式參考（`formats.md`）](https://github.com/lotem/rime-cli/blob/master/docs/formats.md)

## 快速上手

無需安裝 Rust 工具鏈，執行以下腳本即可自動從 GitHub Releases 安裝 `rime` 至 `~/.rime/bin`（Windows 爲 `%USERPROFILE%\.rime\bin`）並配置 `PATH`：

### macOS & Linux

```sh
# 安裝 rime-cli / Install rime-cli
curl -fsSL https://raw.githubusercontent.com/rime/plum/master/rime-install | bash

# 安裝後立即打開交互式選單並部署 / Install and launch interactive menu
curl -fsSL https://raw.githubusercontent.com/rime/plum/master/rime-install | bash -s -- install --select --deploy --frontend auto
```

> **Linux 提示**：預編譯二進制動態鏈接系統 `librime`，請先安裝（如 `sudo apt install librime1`、`sudo pacman -S librime` 或 `sudo dnf install librime`）。

### Windows (PowerShell)

```powershell
# 安裝 rime.exe 至 %USERPROFILE%\.rime\bin / Install rime.exe
irm https://raw.githubusercontent.com/rime/plum/master/rime-install.ps1 | iex
```

> 小狼毫（[Weasel](https://rime.im/download/#windows) 0.11+）「輸入法設定 → 獲取更多輸入方案」與 `rime-install.bat` 亦已無縫對接 `rime.exe`。

### 常用命令

```sh
# 查看工作區與已探測的輸入法前端 / Inspect workspace and detected frontends
rime env

# 瀏覽可用配方 / Browse recipes in the active catalog
rime list
rime list -l :preset

# 交互式多選安裝並自動部署（方向鍵、空白鍵勾選、/ 篩選）/ Interactive multi-select install & deploy
rime install --select --deploy --frontend auto

# 安裝預設方案集或指定配方（以空白分隔參數）/ Install preset or specific recipes
rime install :preset --deploy --frontend auto
rime install prelude luna-pinyin :octagram schema=luna_pinyin variant=hans --deploy --frontend auto

# 預覽執行計劃而不修改檔案 / Dry-run without modifying files
rime install --dry-run :preset
```

## 配方名錄

- **官方名錄**：[catalog.toml](catalog.toml)（`rime-cli` 內置離線快照；在 `~/.rime/config.toml` 加入下方配置即可跟隨上游更新）。
- **社區名錄**：[community.toml](community.toml)（收錄社區維護的第三方方案，按語言與輸入法提供 `:community`、`:community-chinese`、`:community-shape` 等分類集合，與官方名錄分離維護）。

```toml
# ~/.rime/config.toml
catalogs = [
  "rime/plum",
  "rime/plum:community.toml", # 啓用社區名錄 / Community catalog
]

[profile.default]
frontend = "auto"
```

亦可通過 `-c/--catalog` 臨時加載社區名錄（例如 `rime -c rime/plum:community.toml list :community`、`rime -c rime/plum:community.toml install ice --deploy --frontend auto`），或直接引用倉庫子配方（例如 `rime install rime/plum:extra --deploy`）。

啓用方案、管理個人 `recipe.toml` 與發佈配方包請見 [配方指南](https://github.com/rime/home/wiki/Recipes)；完整 TOML 欄位規格見 [`rime-cli` 格式參考](https://github.com/lotem/rime-cli/blob/master/docs/formats.md)。

### 官方配方一覽

| 分類 | 配方（℞） |
| --- | --- |
| **基礎套件** | [`prelude`](https://github.com/rime/rime-prelude) 基礎配置 · [`essay`](https://github.com/rime/rime-essay) 八股文詞庫 |
| **官話音碼** | [`luna-pinyin`](https://github.com/rime/rime-luna-pinyin) 朙月拼音 · [`terra-pinyin`](https://github.com/rime/rime-terra-pinyin) 地球拼音 · [`bopomofo`](https://github.com/rime/rime-bopomofo) 注音 · [`pinyin-simp`](https://github.com/rime/rime-pinyin-simp) 袖珍簡化字拼音 |
| **拼音衍生** | [`double-pinyin`](https://github.com/rime/rime-double-pinyin) 雙拼 · [`combo-pinyin`](https://github.com/rime/rime-combo-pinyin) 宮保拼音 · [`stenotype`](https://github.com/rime/rime-stenotype) 打字速記 |
| **方言與古音** | [`cantonese`](https://github.com/rime/rime-cantonese) 粵語拼音 · [`jyutping`](https://github.com/rime/rime-jyutping) 粵拼 · [`wugniu`](https://github.com/rime/rime-wugniu) 上海吳語 · [`soutzoe`](https://github.com/rime/rime-soutzoe) 蘇州吳語 · [`middle-chinese`](https://github.com/rime/rime-middle-chinese) 中古漢語拼音 |
| **形碼** | [`stroke`](https://github.com/rime/rime-stroke) 五筆畫 · [`cangjie`](https://github.com/rime/rime-cangjie) 倉頡五代 · [`quick`](https://github.com/rime/rime-quick) 速成 · [`wubi`](https://github.com/rime/rime-wubi) 五筆字型 · [`array`](https://github.com/rime/rime-array) 行列三十 · [`scj`](https://github.com/rime/rime-scj) 快速倉頡 |
| **其他** | [`emoji`](https://github.com/rime/rime-emoji) 繪文字 · [`ipa`](https://github.com/rime/rime-ipa) 國際音標 |

## 更新、舊版兼容與進階選項

- **更新**：重新執行一鍵安裝命令，或運行 `bash rime-install cli` / `bash rime-install plum`。
- **舊版 `/plum/` v1 兼容**：`rime-install` / `rime-install.bat` 會自動將常見舊參數（`:preset`、`:extra`、`:all`、`--select`、配方名等）轉交 `rime install`；遇 `*-packages.conf`、雙冒號配方參數或設置 `plum_legacy=1`（Windows 爲 `set use_plum_v1=1`）時自動回退至舊版腳本。
- **環境變量覆蓋**：`RIME_CLI_REPO`（默認 `lotem/rime-cli`）、`RIME_CLI_VERSION`（默認 `latest`）、`RIME_WORKSPACE`（默認 `~/.rime`）、`RIME_BIN_DIR`（默認 `<RIME_WORKSPACE>/bin`）、`RIME_NO_MODIFY_PATH=1`。
- **Unix 發行版打包共享數據**（需 `git`、`librime>=1.3`、`opencc>=1.0.2`）：
  ```sh
  make && sudo make install   # 下載並安裝共享數據 / Download & install shared data
  make preset-bin             # 可選：預編譯預設方案二進制 / Optional: prebuild preset binaries
  ```

## 許可證與鳴謝

- 本倉庫腳本代碼採用 **LGPLv3** 許可證（詳見 [LICENSE](LICENSE)）；各配方數據包許可證請參見各自倉庫，整體可兼容 **GPLv3**。
- 鳴謝開源項目：[Android Pinyin IME](https://source.android.com/)、[新酷音 Chewing](http://chewing.im/)、[ibus-table](https://github.com/acevery/ibus-table)、[OpenCC](https://github.com/BYVoid/OpenCC)、[萌典 moedict](https://www.moedict.tw)、[Rime 翰林院](https://github.com/rime-aca)，以及倉頡（朱邦復）、行列（廖明德）、五筆（王永民）、快速倉頡（麥志洪）、中古漢語拼音（古韻）等輸入法作者與全體 [貢獻者](https://github.com/rime/plum/graphs/contributors)。

---

## English Overview

**/plum/ 2.0** installs and manages Rime input schemata via [rime-cli](https://github.com/lotem/rime-cli) (`rime-plum`), handling recipe catalog resolution, dependency planning, offline `librime` compilation, and cross-platform frontend deployment.

- **Install**: Run the macOS/Linux (`curl ... rime-install | bash`) or Windows PowerShell (`irm ... rime-install.ps1 | iex`) one-liner above to install `rime` into `~/.rime/bin` (or `%USERPROFILE%\.rime\bin`).
- **Use**: Run `rime list` to browse recipes, `rime install --select --deploy --frontend auto` for the interactive menu, or `rime install :preset --deploy --frontend auto` for the default set.
- **Catalogs**: Official recipes live in [catalog.toml](catalog.toml); third-party community recipes live in [community.toml](community.toml) with category meta-recipes (`:community`, `:community-chinese`, `:community-shape`, etc.).
- **Docs**: [Recipes Wiki](https://github.com/rime/home/wiki/Recipes) (enabling schemas, personal `recipe.toml`, publishing packages), [rime.im/recipes](https://rime.im/recipes/) (official showcase), and [`rime-cli` Format Reference (`formats.md`)](https://github.com/lotem/rime-cli/blob/master/docs/formats.md) (TOML specifications).
- **Legacy v1 & Packaging**: Existing `rime-install` arguments and `plum_legacy=1` / `use_plum_v1=1` remain supported. Downstream Unix packagers can build shared data with `make && sudo make install` (and optional `make preset-bin`).
- **License**: Code in `rime/plum` is licensed under **LGPLv3** (see [LICENSE](LICENSE)); the license compatible with all maintained data packages is **GPLv3**.
