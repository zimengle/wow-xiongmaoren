# ForeverAH 无限拍卖快照

适用于《魔兽世界：无限》1.60.1，接口版本 16001。独立运行，手动扫描，只读取拍卖数据。无需安装其他游戏插件，不会自动买卖或上传文件。

## 首次使用

1. 启动无限服，在角色选择界面的插件列表中启用 **ForeverAH 无限拍卖快照**。安装时若游戏已经打开，先完全退出并重启。
2. 与拍卖师对话，点击屏幕上方小窗的 **全量扫描**，也可以输入 `/fah`。小窗可拖动。关闭小窗只会隐藏面板。
3. 保持拍卖行打开，等聊天框出现完成提示。点击 **重载保存** 或输入 `/reload`。正常退出游戏也会保存。大型市场写盘和重新载入可能需要一些时间。
4. 在 `_forever_\WTF\Account\<账号>\SavedVariables\ForeverAH.lua` 查看账号存档。重载后可用 `/fah status` 核对上次完整快照的时间和条数。

[全量接口](https://warcraft.wiki.gg/wiki/API_C_AuctionHouse.ReplicateItems)读取当前拍卖行返回的在售挂单。其他阵营和市场需分别登录对应角色扫描。全量请求通常有约 15 分钟的账号冷却，其他插件发起的请求也可能占用冷却。游戏会在重载界面或退出时[写入 SavedVariables](https://warcraft.wiki.gg/wiki/Saving_variables_between_game_sessions)。

## 导出 CSV

写盘后，双击 `F:\goldvein\Export.cmd`。导出工具默认读取最近修改的账号存档，输出到 `F:\goldvein\Exports\时间_规则集_阵营\`。同名目录已存在时会跳过。历史导出保留在本机。

| 文件 | 用途 |
| --- | --- |
| `auctions.csv` | 每条挂单一行，58 列，关联了挂单外观、词缀、物品资料和市场信息 |
| `prices.csv` | 每个 itemID 一行，37 列，包含价格分布、数量、卖店价和物品资料 |
| `meta.json` | 市场、客户端版本、扫描时间、服务器返回数、读取数、异常数和缺失统计 |

两个 CSV 均为带 BOM 的 UTF-8。可把指定账号的 `ForeverAH.lua` 或备份文件拖到 `F:\goldvein\Export.cmd`。也可以用 PowerShell 指定路径。

```powershell
python -X utf8 "F:\goldvein\export.py" "完整路径\ForeverAH.lua" --out "D:\拍卖快照"
```

导出器只解析带有 `FAH1` 标记的字符串，不执行存档中的 Lua。导出时核验挂单索引、物品关联、记录数和总数量。以公式符号开头的文本在 CSV 中会加单引号，WTF 保留原值。

## 读懂数字

- 金额以铜为单位，1 金等于 10,000 铜。`buyoutPrice` 是整单一口价，`count` 是该单数量，`unitBuyout` 是相除得到的单价。需要精确计算时可用原始总价和件数。
- `minBid` 为起拍价，`minIncrement` 为最小加价，`bidAmount` 为当前出价。只有竞拍的挂单保留在明细和数量统计中，一口价单价列为空。
- `auctionCount` 和 `totalQuantity` 分别是有效挂单数与总件数。`buyoutCount`、`buyoutQuantity` 仅统计有一口价的挂单。纯竞拍对应 `bidOnlyCount`、`bidOnlyQuantity`。
- `minUnit`、`maxUnit` 为最低和最高一口单价。`minUnitQuantity` 是最低价可买到的总件数。`totalBuyout` 为所有整单一口价之和，`meanUnit` 为总价除以一口价总件数。
- `q1Unit`、`medianUnit`、`q3Unit` 是按件数加权的 25%、50%、75% 分位单价，按单价从低到高累计件数，取首次达到目标比例的价格。
- 汇总口径是基础物品 ID。同一 ID 的不同附魔、词缀会合并。比较装备时请看明细的 `itemLink`、`name`、`suffixID`、`enchantID`、`effectiveItemLevel` 和四个宝石字段。[链接字段](https://warcraft.wiki.gg/wiki/ItemString)按客户端实际提供的内容解析。原始链接始终保留在可用的记录中。
- `index` 是本次返回列表中从 0 开始的索引。补读记录可能排在文件末尾。`variantID` 是本次扫描中用于关联显示信息的编号。两者都不能作为跨快照追踪同一挂单的 ID。
- `saleStatus`、`timeLeft` 保留接口原值。不要把剩余时间档位当作精确秒数。[挂单接口](https://wowlua.dev/api/C_AuctionHouse/GetReplicateItemInfo)通常不提供其他玩家的卖家姓名。缺失值留空，布尔值用 1 和 0 表示。快照不能证明挂单已经成交。
- `observedAt` 是收到列表时的 Unix 秒时间戳。`source=cache` 表示复用本次登录期间观察到的列表，时间仍为原始接收时间。

## 完整性和排查

| 命令 | 作用 |
| --- | --- |
| `/fah` 或 `/fah scan` | 请求全量挂单，已有近期可用缓存时直接读取 |
| `/fah status` | 查看进度、最近完整快照和缺失物品资料数 |
| `/fah check` | 查看客户端版本、核心接口、拍卖行状态、缓存条数、市场、预计冷却和上次异常 |
| `/fah price 5530` | 查询某物品的游戏缓存卖店价，将 5530 换为目标物品 ID。查询不会改动快照 |
| `/fah stop` | 停止本次处理。服务器已经接受的请求仍可能占用冷却 |
| `/fah sync` | 手动将当前市场最近一次完整快照的汇总价格同步到 Auctionator（登录及 `/fah` 完成后也会自动同步） |
| `/reload` | 重载整个游戏界面并写盘，等扫描完成后执行 |

本机交易分析平台位于 `F:\goldvein`。双击 `F:\goldvein\Start.cmd` 即可打开[金脉交易台](http://127.0.0.1:18765/)。平台会读取写盘后的完整快照，插件本身可以独立使用。

- **等待超时**。90 秒内未收到可确认的新列表时保留旧快照。其他插件可能先触发了全量请求。若显示“读取缓存”可直接使用，否则等冷却结束再试。旧缓存与新列表数量及抽样价格完全相同时，插件会保守地继续等待。
- **显示不完整**。先看 `meta.json` 中的 `expected`、`rows`、`invalid`，再筛选 `auctions.csv` 的 `issue` 列。API 读取失败、物品 ID 异常、数量异常、价格异常会单独标记，相关记录排除在汇总之外。导出目录带 `_INCOMPLETE` 后缀。
- **缺少物品资料**。插件会补读未缓存的挂单，并重试物品资料。缺少名称、链接或卖家不影响有效价格。可查看 `missingInfo`、`missingLinks`、`missingItems`、`withOwner`。完整仅表示本次服务器返回的每个索引都已有有效价格和数量。
- **找不到文件**。确认扫描完成后已经重载或正常退出。检查账号级 SavedVariables 文件夹。若多个账号都用过此插件，可手动指定存档。

## WTF 数据结构

`ForeverAHDB.markets` 按地区、规则集、服务器名和角色阵营分别保存最新一次完整快照。下次成功扫描会替换同一市场的旧快照。需要历史数据时，每次写盘后导出一次。另有一个账号级 `ForeverAHDB.incomplete` 位置保存最近的异常快照。同一市场成功后会清除相应异常快照。

每份快照有直接可读的 `meta` 表，以及 `header`、`info`、`auctions`、`variants`、`items`、`prices`。明细按约 8 KiB 分块，减少重复保存字段名和链接。数据块格式为 `FAH1|observedAt|表名|内容`，从左最多切分三次。内容先按英文分号分行，再按英文逗号分列，最后做一次百分号解码。字段顺序见 `header`。跨表关联使用同一份快照的 `variantID` 和 `itemID`。
