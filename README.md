# PHP 7.3.33 ZTS musl 静态构建

用 Zig 作为交叉编译器，从源码构建**完全静态**、**ZTS** 的 PHP 7.3.33 CLI，
内置 `ds`、`igbinary`、`yaml`、`leveldb`、`pthreads`，主要面向
PocketMine/Genisys/Zenith 这类需要 pthreads 的旧核心。

两个目标平台都是原生构建：`aarch64-linux-musl` 跑在 GitHub 的
`ubuntu-24.04-arm` 原生 ARM Runner 上，`x86_64-linux-musl` 跑在
`ubuntu-24.04` 上。configure 的运行期探测在目标架构上直接执行，不使用 QEMU。

aarch64 那一条已在 CI 跑通（约 8 分钟），产物下载到 Termux/Android 手机上
原生运行，`tests/verify.php` 全部通过。

## 已验证基线

本仓库的参数不是猜的，来自一台 Termux/aarch64 设备上实际构建成功并运行过的
二进制：

- `file php` → `ELF 64-bit LSB executable, ARM aarch64, statically linked`
- `readelf -l` 无 `INTERP`，`readelf -d` 无 `NEEDED`
- `php -v` → `PHP 7.3.33 (cli) ( ZTS )`
- `ds`/`igbinary`/`yaml`/`leveldb`/`pthreads` 全部加载并通过运行时测试
- `yaml_emit`、`Thread`、`Ds\Vector`、`igbinary_serialize`、`LevelDB` 可用

`tests/verify.php` 就是把当时的运行时检查固化下来的版本。

## 产物

每个架构产出两个包：

```
<name>-cli.tar.xz   仅 CLI：php、LICENSE、BUILD-INFO.txt
<name>-all.tar.xz   CLI/CGI/FPM/phpdbg 四件套，
                    外加 php.ini-production/development 与 etc/ 下的 FPM 模板
```

其中 `<name>` 为 `php-7.3.33-zts-linux-<arch>-musl-static`。

两个包不是简单的裁剪关系：pthreads 扩展在 MINIT 阶段就拒绝 `cgi`/`fpm`
（只允许 `cli`、`phpdbg`），所以 `-all` 包必须不编译 pthreads，否则
`php-cgi`/`php-fpm` 启动即致命错误。需要 pthreads、跑 PocketMine/Zenith
时请用 `-cli` 包；需要 Web 部署时用 `-all` 包。

这是 **Linux/musl** 二进制，不是 Android/Bionic 构建；aarch64 版本在
Termux/Android 上实测可运行，x86_64 版本已在 qemu-user 下验证。

## 仓库结构

```
versions.env                      固定版本的依赖清单 + sha256
scripts/lib.sh                    公共环境（目标、路径、pkg-config 隔离）
scripts/00-install-tools.sh       宿主机工具
scripts/01-setup-zig.sh           下载 Zig、生成 zigcc/zigcxx/zigar 包装脚本
scripts/02-fetch-sources.sh       下载并校验所有源码包
scripts/03-build-dependencies.sh  构建 13 个静态依赖
scripts/04-prepare-php.sh         解包 PHP、打补丁、导入扩展、buildconf
scripts/05-configure-php.sh       configure + 静态链接修正
scripts/06-build-php.sh           make
scripts/07-verify-php.sh          ELF/静态/ZTS/扩展/运行时验证
scripts/08-package.sh             打包
patches/php/                      PHP 源码补丁（musl 相关）
extensions/                       五个扩展的源码（已清除构建产物）
tests/verify.php                  运行时检查
```

## 依赖版本

`zlib 1.2.13`、`openssl 1.1.1w`、`curl 8.1.2`、`libxml2 2.9.14`、
`libzip 1.10.1`、`gmp 6.2.1`、`libpng 1.6.39`、`libjpeg-turbo 2.1.5`、
`libwebp 1.3.2`、`freetype 2.13.0`、`libyaml 0.2.5`、`leveldb 1.23`、
`snappy 1.1.10`。

PHP 7.3 自带 oniguruma/pcre2/libsqlite3，因此**不需要**外部
`oniguruma/pcre2/sqlite3`；`EXTRA_LIBS` 里也没有 `-lonig/-lpcre2/-lsqlite3`。

## 相对本机成功记录的五处刻意差异

1. **freetype 统一走 musl 前缀**。原构建 `--with-freetype-dir` 指向的是
   Termux bionic 前缀，靠 `-L musl/lib` 先命中才没出错。CI 里统一用
   `$MUSL_PREFIX`，并生成一个 `freetype-config` 垫片（freetype 2.13 已不再
   提供该脚本，而 PHP 7.3 的 `ext/gd` 只会调用它）。
2. **C++ 运行时改用 Zig 自带 libc++**。原构建用的是 musl-cross 的
   `libstdc++.a`；CI 里 `leveldb`/`snappy` 全部用 `zig c++` 编译，最终链接
   追加 `-lc++ -lc++abi`，不再依赖外部工具链。
3. **libzip 用 CMake 构建**（1.10 起已移除 autotools），关闭所有加密后端，
   只保留 zlib。
4. **jpeg-turbo 关闭 SIMD**，避免在 ARM Runner 上引入额外的汇编工具链依赖。
5. **iconv 只用 libc 内置实现**。musl 的 iconv 在 libc 里；PHP 7.3 的
   `ext/iconv` 在没给 `--with-iconv=DIR` 时会去 `/usr/local /usr` 找头文件，
   在 Ubuntu runner 上会命中 glibc 的 `/usr/include` 并把
   `-I/usr/include -L/usr/lib` 加进全局 CFLAGS/LDFLAGS，后续所有探测都会
   读到 glibc 头文件（表现为 igbinary 的 `stdbool.h not exists`）。补丁
   `0004-iconv-libc-no-host-include.patch` 让 libc 内置时不再搜索宿主前缀。

另外，`EXTRA_LIBS` 会被包进 `-Wl,--start-group ... -Wl,--end-group`：
静态归档对顺序敏感，而记录里的 `-lstdc++ -lsnappy ...` 是手工加进 Makefile 的。

## 运行

GitHub 上：Actions → `Build PHP 7.3.33 ZTS musl (static)` → Run workflow。

本机（同为 aarch64 的 Linux/Termux）可以逐段跑：

```bash
export TARGET=aarch64-linux-musl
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

失败时先看 Actions 里上传的 `logs-<target>` 工件：

```
build/logs/<step>.log
build/php-src/config.log
build/php-src/config.nice
build/php-src/Makefile
```

## 许可证

构建脚本本身可视为 MIT。产物包含 PHP（PHP License 3.01）及若干第三方库，
详见 `LICENSES.md`。
