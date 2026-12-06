# 第三方组件与许可证

本仓库只包含构建脚本、补丁和扩展源码；产物中静态链接了下列组件。

## 构建脚本

MIT（可自由使用/修改/再发布）。

## 内置 PHP 扩展（`extensions/`）

| 扩展 | 版本 | 许可证 | 上游 |
|---|---|---|---|
| ds | 1.4.0 | MIT (`extensions/ds/LICENSE`) | php-ds/ext-ds |
| igbinary | 3.2.15 | BSD-3-Clause (`extensions/igbinary/COPYING`) | igbinary/igbinary |
| yaml | 2.2.4 | MIT (`extensions/yaml/LICENSE`) | php/pecl-file_formats-yaml |
| leveldb | 0.3.0 | PHP License 3.01 (`extensions/leveldb/LICENSE`) | php/pecl-database-leveldb |
| pthreads | 3.2.1-dev, commit `4d1c2483ceb459ea4284db4eb06646d5715e7154` | PHP License 3.01 (`extensions/pthreads/LICENSE`) | krakjoe/pthreads |

pthreads 使用 krakjoe 原版而非 pmmp fork，因为参照构建用的就是这一支。

## 依赖库（构建时下载，不随仓库分发）

| 库 | 版本 | 许可证 |
|---|---|---|
| zlib | 1.2.13 | zlib License |
| OpenSSL | 1.1.1w | OpenSSL License + SSLeay License |
| curl | 8.1.2 | curl License (MIT-like) |
| libxml2 | 2.9.14 | MIT |
| libzip | 1.10.1 | BSD-3-Clause |
| gmp | 6.2.1 | LGPL-3.0-or-later / GPL-2.0-or-later |
| libpng | 1.6.39 | libpng License |
| libjpeg-turbo | 2.1.5 | BSD-3-Clause / IJG |
| libwebp | 1.3.2 | BSD-3-Clause |
| freetype | 2.13.0 | FreeType License / GPL-2.0 |
| libyaml | 0.2.5 | MIT |
| leveldb | 1.23 | BSD-3-Clause |
| snappy | 1.1.10 | BSD-3-Clause |
| musl (经 Zig 提供) | Zig 0.16.0 内置 | MIT |
| Zig / libc++ | 0.16.0 | MIT / Apache-2.0 with LLVM exception |

PHP 7.3.33 本体为 PHP License 3.01，打包时随附 `LICENSE`。
发布二进制前请自行确认上述许可证的分发义务（尤其是 GPL/LGPL 组件的源码提供要求）。
