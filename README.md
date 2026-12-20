# PHP 5.6/7.0-7.4/8.0-8.3 ZTS musl 静态构建

用 Zig 作为交叉编译器，从源码构建**完全静态**、**ZTS** 的 PHP，内置
`igbinary`、`yaml`、`leveldb`（PHP 7.0+ 另带 `ds`），主要面向
PocketMine/Genisys/Zenith 这类需要线程扩展的核心。

支持十个 PHP 版本：

- `5.6.40`：PHP 5.6 最后一个版本，使用 krakjoe/pthreads `2.0.10`、yaml `1.3.2`、igbinary `2.0.8`、leveldb `0.1.5`（已补上 ZLIB 压缩常量）；不含 `ds` 和 `openssl`
- `7.4.33`：PHP 7.4 最后一个版本，使用 PocketMine 的 pmmp/pthreads `4.0.0`、ds `1.4.0`、yaml `2.2.4`，SQLite 使用外部 `3.40.1`
- `7.3.33`：原有基线，使用 krakjoe/pthreads `3.2.1dev`
- `7.2.34`：PHP 7.2 最后一个版本，使用 krakjoe/pthreads `3.2.1dev`
- `7.1.33`：PHP 7.1 最后一个版本，使用 krakjoe/pthreads `3.1.7dev`、yaml `2.2.4`、ds `1.3.0`
- `7.0.33`：PHP 7.0 最后一个版本，使用 krakjoe/pthreads `3.1.6`、yaml `2.0.4`、ds `1.3.0`
- `8.0.30`：PHP 8.0 最后一个版本，使用 PocketMine 的 pmmp/pthreads `4.2.1`
- `8.1.34`：PHP 8.1 最后一个版本，使用 pmmpthread `6.3.0`、ds `1.6.0`、yaml `2.3.0`
- `8.2.37`：PHP 8.2 最新安全版本，使用 pmmpthread `6.3.0`、ds `1.6.0`、yaml `2.3.0`
- `8.3.38`：PHP 8.3 最新安全版本，使用 pmmpthread `6.3.0`、ds `1.6.0`、yaml `2.3.0`

扩展版本按 PHP 系列选择：

| PHP 版本 | pthreads / pmmpthread | ds | igbinary | yaml | leveldb |
|---|---|---|---|---|---|
| 5.6.40 | pthreads 2.0.10 | — | 2.0.8 | 1.3.2 | 0.1.5 |
| 7.0.33 | pthreads 3.1.6 | 1.3.0 | 3.2.16 | 2.0.4 | 0.3.0 (pmmp) |
| 7.1.33 | pthreads 3.1.7dev | 1.3.0 | 3.2.16 | 2.2.4 | 0.3.0 (pmmp) |
| 7.2.34 | pthreads 3.2.1dev | 1.4.0 | 3.2.16 | 2.2.4 | 0.3.0 (pmmp) |
| 7.3.33 | pthreads 3.2.1dev | 1.4.0 | 3.2.16 | 2.2.4 | 0.3.0 (pmmp) |
| 7.4.33 | pthreads 4.0.0 (pmmp) | 1.4.0 | 3.2.16 | 2.2.4 | 0.3.0 (pmmp) |
| 8.0.30 | pthreads 4.2.1 (pmmp) | 1.4.0 | 3.2.16 | 2.2.4 | 0.3.0 (pmmp) |
| 8.1.34 | pmmpthread 6.3.0 | 1.6.0 | 3.2.16 | 2.3.0 | 0.3.0 (pmmp) |
| 8.2.37 | pmmpthread 6.3.0 | 1.6.0 | 3.2.16 | 2.3.0 | 0.3.0 (pmmp) |
| 8.3.38 | pmmpthread 6.3.0 | 1.6.0 | 3.2.16 | 2.3.0 | 0.3.0 (pmmp) |

`pthreads 3.2.1dev` 明确要求 PHP >= 7.2，因此 PHP 7.0 使用 `3.1.6`，
PHP 7.1 使用加入 7.2 限制之前的最后一个 `3.1.7dev` 快照，PHP 5.6 使用
`2.0.10`；PHP 7.4 使用要求 PHP >= 7.4 的 pmmp/pthreads `4.0.0`，PHP 8.0
使用 pmmp/pthreads `4.2.1`，PHP 8.1 及以上改用
`pmmp/pthreads` 6.x，扩展名变为 `pmmpthread`，配置参数为
`--enable-pmmpthread`。`yaml 2.2.4` 要求 PHP >= 7.1，因此 7.0 使用
`2.0.4`、5.6 使用 `1.3.2`，8.1+ 使用 `2.3.0`；`ds 1.4.0` 官方最低要求
PHP 7.3，因此 7.0/7.1 使用 `1.3.0`，8.1+ 使用保留 `Ds\Vector` API 的
`1.6.0`（不要用 2.x，2.x 重构并移除了 Vector 等旧类）；PHP 5.6 没有兼容的
`ds` 版本，直接省略；`igbinary 3.2.16` 和 `pmmp/php-leveldb`（0.3.0）要求
PHP >= 7.0，因此 5.6 使用 `2.0.8` 和 `0.1.5`。PHP 7.0-7.4 与 8.0-8.3 的
`leveldb` 使用 PocketMine 的 `pmmp/php-leveldb` + `pmmp/leveldb`（而不是
Google 原版 1.23），
支持 Minecraft: Bedrock 地图所需的 `LEVELDB_ZLIB_COMPRESSION`、
`LEVELDB_ZLIB_RAW_COMPRESSION` 以及 `LEVELDB_ZSTD_COMPRESSION` 常量（本构建
启用 ZLIB 压缩，禁用 Snappy/Zstd）。PHP 5.6 的旧扩展 `0.1.5` 也补齐了这些
压缩常量。
另外 PHP 5.6 的 `ext/openssl` 不支持 OpenSSL 1.1，因此 5.6 版本省略
`--with-openssl`（`curl` 仍静态链接 OpenSSL 1.1.1w）。

三个目标架构：

- `x86_64-linux-musl`（`x86_64`）
- `aarch64-linux-musl`（`aarch64`）
- `arm-linux-musleabihf`（`armv7`，对应 Android 的 armeabi-v7a）

`aarch64` 与 `x86_64` 在 CI 中使用原生 Runner，configure 的运行期探测直接
在目标架构执行。`armv7` 没有 GitHub Runner，因此借用 aarch64 Runner，通过
`qemu-arm-static` + binfmt_misc 执行 configure 探测；构建开始前会先编译并
运行一个 ARM 探针，跑不起来就直接失败。

## 一键编译

```bash
./build.sh 8.3.38                 # 不写架构：自动使用当前机器架构
./build.sh 8.1.34 aarch64         # 指定版本和架构
./build.sh 7.4.33                 # 也可以直接编译 PHP 7.4
./build.sh armv7 7.2.34           # 架构和版本顺序也可以反过来
./build.sh --version 7.3.33 --arch x86_64
```

- **版本必填**：省略版本时会打印用法并以退出码 `1` 退出。
- **架构可选**：省略时根据 `uname -m` 自动判断当前机器架构；也支持写完整
  target 名（如 `x86_64-linux-musl`）。
- 支持版本：`5.6.40`、`7.0.33`、`7.1.33`、`7.2.34`、`7.3.33`、`7.4.33`、
  `8.0.30`、`8.1.34`、`8.2.37`、`8.3.38`。
- 脚本会先执行 `00`～`03` 准备宿主机工具、Zig 和静态依赖，然后依次为
  `cli`（含线程扩展）和 `phpdbg`（不含线程扩展）执行 `04`～`08`。
- 目标架构与宿主机不同时，运行时探测需要 qemu/binfmt 支持。
- 成品输出到 `output/`，中间文件在 `build/`，源码包在 `downloads/`。

## 已验证基线

本仓库的参数不是猜的，来自一台 Termux/aarch64 设备上实际构建成功并运行过的
二进制，并已在 CI 中覆盖三个架构与十个 PHP 版本：

- `file php` → `ELF ... statically linked`
- `readelf -l` 无 `INTERP`，`readelf -d` 无 `NEEDED`
- `php -v` 显示对应 PHP 版本与 `( ZTS )`
- `igbinary`/`yaml`/`leveldb` 与线程扩展全部加载并通过运行时测试（PHP 7+ 另含 `ds`）
- `yaml_emit`、`Thread`、`igbinary_serialize`、`LevelDB` 可用（PHP 7+ 另验证 `Ds\Vector`）
- `LEVELDB_ZLIB_COMPRESSION` / `LEVELDB_ZLIB_RAW_COMPRESSION` 常量存在，且能使用 ZLIB 压缩创建、读写并重新打开 LevelDB 数据库
- PHP 5.6.40 验证了 `pthreads 2.0.10`、`yaml 1.3.2`、`igbinary 2.0.8`、`leveldb 0.1.5`，并确认不含 `ds`/`openssl`
- PHP 7.4.33 验证了 pmmp/pthreads `4.0.0`、ds `1.4.0`、yaml `2.2.4` 与 SQLite `3.40.1`
- PHP 8.0.30 额外验证了 SQLite `3.40.1`（含 FTS5）与 pmmp/pthreads `4.2.1`
- PHP 8.1.34 / 8.2.37 / 8.3.38 验证了 `pmmpthread 6.3.0`（含 `ThreadSafe`/`ThreadSafeArray`）、`ds 1.6.0`、`yaml 2.3.0` 与 SQLite `3.40.1`

`tests/verify.php` 与 `tests/phpdbg-check.php` 固化了这些运行时检查；测试脚本
通过 `EXPECTED_PHP_VERSION` 匹配当前构建的 PHP 版本。

## 产物

每个架构和版本产出四个包（两个变体 × 是否 strip）：

```
<name>-cli.tar.xz          CLI，含线程扩展（PocketMine/Zenith 用这个）
<name>-cli-debug.tar.xz    同上，未 strip，带 DWARF 4 调试信息
<name>-phpdbg.tar.xz       phpdbg 调试器，未 strip 的见 -phpdbg-debug
<name>-phpdbg-debug.tar.xz
```

其中 `<name>` 为 `php-<version>-zts-linux-<arch>-musl-static`。每个包内是
对应二进制、`LICENSE` 和 `BUILD-INFO.txt`（写明变体、是否带符号）。

`cli` 与 `phpdbg` 必须分开编译：pthreads/pmmpthread 在 MINIT 阶段只允许
`cli`、`phpdbg`、`homegear`，并且明确标注 phpdbg "needs work"，因此 `phpdbg`
变体不带线程扩展。需要线程、跑 PocketMine/Zenith 时用 `cli` 包。

调试包与发布包来自同一份 `-O2` 编译产物，只是不执行 strip，所以两者的
机器码一致，便于用发布包复现、用调试包分析符号。

这是 **Linux/musl** 二进制，不是 Android/Bionic 构建；aarch64 版本在
Termux/Android 上实测可运行，x86_64、aarch64、armv7 均已通过对应运行环境
（含 qemu-user）验证。

## 仓库结构

```
build.sh                          一键编译脚本（版本必填，架构可自动识别）
versions.env                      固定版本的依赖清单 + sha256
scripts/lib.sh                    公共环境（目标、路径、pkg-config 隔离）
scripts/00-install-tools.sh       宿主机工具
scripts/01-setup-zig.sh           下载 Zig、生成 zigcc/zigcxx/zigar 包装脚本
scripts/02-fetch-sources.sh       下载并校验所有源码包
scripts/03-build-dependencies.sh  构建静态依赖（含 SQLite）
scripts/04-prepare-php.sh         解包 PHP、打补丁、导入扩展、buildconf
scripts/05-configure-php.sh       configure + 静态链接修正
scripts/06-build-php.sh           make
scripts/07-verify-php.sh          ELF/静态/ZTS/扩展/运行时验证
scripts/08-package.sh             打包
patches/php/5.6/                  PHP 5.6 源码补丁
patches/php/7.0/                  PHP 7.0 源码补丁
patches/php/7.1/                  PHP 7.1 源码补丁
patches/php/7.2/                  PHP 7.2 源码补丁
patches/php/7.3/                  PHP 7.3 源码补丁
patches/php/7.4/                  PHP 7.4 源码补丁
patches/php/8.0/                  PHP 8.0 源码补丁
patches/php/8.1/                  PHP 8.1 源码补丁
patches/php/8.3/                  PHP 8.3 源码补丁
extensions/                       扩展源码（pthreads 3.2.1dev、pthreads-2.0.10、
                                  pthreads-3.1.6、pthreads-3.1.7dev、pthreads-4.0.0、
                                  pthreads-4.2.1、pmmpthread-6.3.0、yaml-1.3.2、
                                  yaml-2.0.4、yaml-2.3.0、ds-1.3.0、ds-1.6.0、
                                  igbinary-2.0.8、leveldb-0.1.5 等；
                                  extensions/leveldb 为 pmmp/php-leveldb 88071eb）
tests/verify.php                  运行时检查
tests/phpdbg-check.php            phpdbg 变体检查
```

## 依赖版本

`zlib 1.2.13`、`openssl 1.1.1w`、`curl 8.1.2`、`libxml2 2.9.14`、
`sqlite 3.40.1`、`libzip 1.10.1`、`gmp 6.2.1`、`libpng 1.6.39`、
`libjpeg-turbo 2.1.5`、`libwebp 1.3.2`、`freetype 2.13.0`、
`libyaml 0.2.5`、`pmmp/leveldb 1c75644`（基于 1.23，支持 ZLIB/ZSTD）、`snappy 1.1.10`。

PHP 5.6-7.3 自带 oniguruma/PCRE/libsqlite3，因此不需要外部
`oniguruma/pcre2/sqlite3`；PHP 7.4 起移除了内置 SQLite，因此额外构建并链接
SQLite 3.40.1 以提供 `sqlite3` 与 `pdo_sqlite` 扩展。PHP 7.4 也不再内置
oniguruma，因此和 PHP 8.x 一样关闭 `mbregex`（`--disable-mbregex`）。

## 构建要点与补丁

1. **freetype**：PHP 5.6-7.3 统一走 `$MUSL_PREFIX`，并生成 `freetype-config`
   垫片（freetype 2.13 已不再提供该脚本，而 PHP 5.6-7.3 的 `ext/gd` 只会调用
   它）。PHP 8.x 改用 pkg-config（`--enable-gd --with-freetype` 等）。
2. **C++ 运行时与 LevelDB**：`pmmp/leveldb`、`snappy` 全部用 `zig c++` 编译，
   最终链接追加 `-lc++ -lc++abi`，不依赖外部 libstdc++。LevelDB 关闭 Snappy/Zstd、
   启用 ZLIB，并链接同一份 musl 静态 `libz.a`；扩展使用 `pmmp/php-leveldb`
   以暴露 Bedrock 地图需要的 ZLIB/ZSTD 压缩常量。
3. **libzip**：1.10 起已移除 autotools，使用 CMake 构建并关闭所有加密后端，
   只保留 zlib。
4. **jpeg-turbo**：关闭 SIMD，避免在 ARM Runner 上引入额外的汇编工具链依赖。
5. **musl 兼容补丁**：PHP 5.6-7.3 需要 `readdir_r`、`fopencookie` seeker
   以及 iconv 不搜索宿主前缀的补丁；PHP 7.3 还需要 `php_time(NULL)` 补丁；
   PHP 7.4 只需要 `fopencookie` seeker 与 iconv 补丁；
   PHP 8.0/8.1 只需 `fopencookie` seeker 补丁；PHP 8.2 上游已修复
   seeker，不需要源码补丁；PHP 8.3 不需要 `fopencookie` 补丁，但需要
   AVX512/evex512 的 Clang 兼容补丁（`patches/php/8.3/`）。补丁按 PHP
   系列放在 `patches/php/<major.minor>/` 下，由 `04-prepare-php.sh` 自动应用；
   没有补丁目录的 PHP 系列会跳过。
   PHP 5.6 的 `readdir_r`/`fopencookie` 上下文不同，使用独立生成的补丁。
6. **SQLite 构建**：Zig C 驱动会按空格拆分 `DEFS` 中的宏，`build_sqlite()`
   会修正 `PACKAGE_STRING` 宏，并只构建/安装库、头文件与 pkg-config 文件。
7. **PHP 5.6**：省略 `--with-openssl`（`ext/openssl` 与 OpenSSL 1.1 不兼容）、
   不构建 `ds`，GD 没有 WebP 选项；`ext/gd`/`ext/zip` 通过
   `--with-zlib-dir="$MUSL_PREFIX"` 使用 musl zlib。PHP 5.6 tarball 里的
   `configure` 比自带的 `config.m4` 新，`04-prepare-php.sh` 会先删除旧的
   `configure` 与 `main/php_config.h.in`，确保 `buildconf` 把新扩展配置和补丁
   编入 configure。
8. **PHP 7.4**：使用 pmmp/pthreads `4.0.0`、ds `1.4.0`、yaml `2.2.4`；
   configure 改为 pkg-config 方式（GD/libxml/zip/curl/zlib/openssl/sqlite3），
   仍使用 `--enable-maintainer-zts`，没有 `--disable-opcache-jit`；SQLite 使用
   外部 `3.40.1`，并关闭 `mbregex`。
9. **PHP 8.1+**：使用 `pmmpthread 6.3.0`（配置参数 `--enable-pmmpthread`，
   扩展名 `pmmpthread`）、`ds 1.6.0`、`yaml 2.3.0`；`phpdbg` 变体同样不包含
   `pmmpthread`。armv7 交叉编译时 `05-configure-php.sh` 会传入
   `--build/--host=arm-unknown-linux-gnu`，让 PHP 8.1+ 的 fiber 汇编选择
   arm32 文件而不是 arm64。

`EXTRA_LIBS` 会被包进 `-Wl,--start-group ... -Wl,--end-group`：静态归档对
顺序敏感，脚本会把缺失的 C++ 运行时和 libwebp 的 `sharpyuv` 一起补进链接。

## 运行

GitHub 上：Actions 中提供 11 个工作流：

- `Build PHP 5.6/7.0/7.1/7.2/7.3/7.4/8.0/8.1/8.2/8.3 ZTS musl (static)`（`build.yml`）：一次构建全部版本，矩阵包含 10 个版本 × 3 个架构 × 2 个变体，共 60 个任务；推送到 `main` 时自动运行。
- `Build PHP 5.6.40 ZTS musl (static)`（`build-5.6.yml`）：仅构建 5.6.40，共 6 个任务，手动 Run workflow。
- `Build PHP 7.0.33 ZTS musl (static)`（`build-7.0.yml`）：仅构建 7.0.33，共 6 个任务，手动 Run workflow。
- `Build PHP 7.1.33 ZTS musl (static)`（`build-7.1.yml`）：仅构建 7.1.33，共 6 个任务，手动 Run workflow。
- `Build PHP 7.2.34 ZTS musl (static)`（`build-7.2.yml`）：仅构建 7.2.34，共 6 个任务，手动 Run workflow。
- `Build PHP 7.3.33 ZTS musl (static)`（`build-7.3.yml`）：仅构建 7.3.33，共 6 个任务，手动 Run workflow。
- `Build PHP 7.4.33 ZTS musl (static)`（`build-7.4.yml`）：仅构建 7.4.33，共 6 个任务，手动 Run workflow。
- `Build PHP 8.0.30 ZTS musl (static)`（`build-8.0.yml`）：仅构建 8.0.30，共 6 个任务，手动 Run workflow。
- `Build PHP 8.1.34 ZTS musl (static)`（`build-8.1.yml`）：仅构建 8.1.34，共 6 个任务，手动 Run workflow。
- `Build PHP 8.2.37 ZTS musl (static)`（`build-8.2.yml`）：仅构建 8.2.37，共 6 个任务，手动 Run workflow。
- `Build PHP 8.3.38 ZTS musl (static)`（`build-8.3.yml`）：仅构建 8.3.38，共 6 个任务，手动 Run workflow。

发布版本时标签使用日期命名（例如 `v2026-12-19`），不再把 PHP 版本写进
标签；已有的 `v7.2.34-7.3.33-8.0.30` 发布保持不动。

本机推荐直接使用 `./build.sh <版本> [架构]`；也可以手动逐段执行：

```bash
export TARGET=aarch64-linux-musl   # 或 x86_64-linux-musl / arm-linux-musleabihf
export PHP_VERSION=8.3.38          # 5.6.40 / 7.0.33 / 7.1.33 / 7.2.34 / 7.3.33 / 7.4.33 / 8.0.30 / 8.1.34 / 8.2.37 / 8.3.38
export VARIANT=cli                 # cli 或 phpdbg
bash scripts/00-install-tools.sh
bash scripts/01-setup-zig.sh
bash scripts/02-fetch-sources.sh
bash scripts/03-build-dependencies.sh
bash scripts/04-prepare-php.sh
bash scripts/05-configure-php.sh
bash scripts/06-build-php.sh
bash scripts/07-verify-php.sh
bash scripts/08-package.sh
```

所有中间产物都在 `build/`，源码包在 `downloads/`，成品在 `output/`，
三者都不进版本库。

## 排错入口

失败时先看 Actions 里上传的 `logs-<version>-<target>-<variant>` 工件，或本机：

```
build/logs/<step>.log
build/php-src-<version>-<variant>/config.log
build/php-src-<version>-<variant>/config.nice
build/php-src-<version>-<variant>/Makefile
```

## 许可证

构建脚本本身可视为 MIT。产物包含 PHP（PHP License 3.01）及若干第三方库，
详见 `LICENSES.md`。
