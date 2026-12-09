# AI 协作规则

- 本项目用 [ios-ci-workflows](https://github.com/wenjinliuu/ios-ci-workflows) 编译和测试；本地不跑 Xcode。改完代码 push，读 Build & Test 的测试报告再修。
- 新功能必须带测试；能用逻辑测试验证的不写成 UI 测试；UI 测试按条件等待，不用 sleep 固定等。
- 删测试只有三种理由：功能已删除、和另一个测试完全重复、已被更便宜的测试覆盖；删测试、改断言的预期值都要在提交里写明理由。
- 有意改了界面：手动运行 Build & Test 并勾选 record_snapshots，再跑一次确认变绿，并说明改了哪些页面。
- PR 上只跑快线（逻辑、迁移、快照）；改了界面交互、关键流程或 UI 测试时，合并前手动跑一次 Build & Test 的 ui（或 full）。
- 涉及 CloudBase 时，先执行 `npx skills add tencentcloudbase/cloudbase-skills` 并读取 cloudbase-guidelines。
- 部署只走 git → CI；MCP 只用来查数据、看日志、排查问题；AI 默认只连测试环境。
- 更多细节见 ios-ci-workflows 的 Skill：skills/ios-ci-workflows/SKILL.md。

## 这个仓库自己要知道的

- 工程由 XcodeGen 从 `project.yml` 生成，**不提交** `Crate.xcodeproj`：改了 target、依赖或设置，改 `project.yml`。
- 构建前必须先备好框架：`Scripts/ci-prepare.sh`（CI 里由 `.ios-ci.yml` 的 `generate_command` 调用）。缺 GPU 框架时 VM 降级为 2D，构建仍通过；缺 StikJIT 直接失败。
- 引擎 `Crate.xcframework` 来自 crate 的 release，由 `Scripts/fetch-crate.sh` 钉住版本和 SHA-256；引擎的 C API 变了要同时改这里。
- 客户机侧的 agent（`guest/crate-agent.c`，在 crate 引擎仓库）由 `Scripts/build-agent.sh` 交叉编译，不进 App 的构建。
- 这是一个终端 App：没有桌面、没有显示设备、没有 virtio 键盘/平板。唯一的界面是 `TerminalScreen`（串口控制台），用的是 guest 的 `ttyAMA0`。
- 镜像只有一个源：`https://github.com/H18078/arm64-images` 的 `catalog.json`（`debian-minimal`，无桌面）。改镜像地址只改 `CatalogImage.swift` 的 `Catalog.url`。
- GPU 框架（virglrenderer、ANGLE、MoltenVK、KosmicKrisp）不再嵌入，构建不再需要 `Frameworks/GPU`；`Scripts/fetch-frameworks.sh` 仍会取它们，可以按需裁掉。
