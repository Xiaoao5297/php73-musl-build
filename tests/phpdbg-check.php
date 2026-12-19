<?php
// Runtime checks for the phpdbg variant: it must work as a debugger and must
// not carry the thread extension (pthreads/pmmpthread), whose phpdbg support
// is marked "needs work" upstream.

$fail = 0;
function check($ok, $msg)
{
    global $fail;
    if ($ok) {
        echo "ok   $msg\n";
    } else {
        echo "FAIL $msg\n";
        $fail++;
    }
}

$expectedVersion = getenv('EXPECTED_PHP_VERSION') ?: '7.3.33';
check(PHP_VERSION === $expectedVersion, "php version is $expectedVersion");
check(defined('PHP_ZTS') && PHP_ZTS === 1, 'ZTS is enabled');
check(PHP_SAPI === 'phpdbg', 'running under phpdbg (got ' . PHP_SAPI . ')');
$threadExt = PHP_VERSION_ID >= 80100 ? 'pmmpthread' : 'pthreads';
check(!extension_loaded($threadExt), "$threadExt is absent");

if (PHP_VERSION_ID >= 70000) {
    foreach (array('ds', 'igbinary', 'yaml', 'leveldb') as $ext) {
        check(extension_loaded($ext), "extension $ext is loaded");
    }
    check(class_exists('Ds\\Vector'), 'Ds\\Vector exists');
} else {
    foreach (array('igbinary', 'yaml', 'leveldb') as $ext) {
        check(extension_loaded($ext), "extension $ext is loaded");
    }
    check(!extension_loaded('ds'), 'ds is absent (requires PHP 7+)');
}
check(function_exists('yaml_emit'), 'yaml_emit exists');
check(class_exists('LevelDB'), 'LevelDB exists');
check(defined('LEVELDB_ZLIB_COMPRESSION') && LEVELDB_ZLIB_COMPRESSION === 2, 'leveldb ZLIB compression constant');
check(defined('LEVELDB_ZLIB_RAW_COMPRESSION') && LEVELDB_ZLIB_RAW_COMPRESSION === 4, 'leveldb ZLIB_RAW compression constant');

echo $fail === 0 ? "phpdbg checks passed\n" : "$fail check(s) failed\n";
exit($fail === 0 ? 0 : 1);
