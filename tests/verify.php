<?php
/*
 * Runtime checks for the static ZTS build.
 * Run with: php -n tests/verify.php
 */

$failures = 0;

function check($label, $ok, $detail = '')
{
    global $failures;
    if ($ok) {
        echo "ok   $label\n";
        return;
    }
    $failures++;
    echo "FAIL $label" . ($detail !== '' ? " ($detail)" : '') . "\n";
}

$expectedVersion = getenv('EXPECTED_PHP_VERSION') ?: '7.3.33';
check("php version is $expectedVersion", PHP_VERSION === $expectedVersion, PHP_VERSION);

$zts = defined('PHP_ZTS') && PHP_ZTS;
check('ZTS is enabled', (bool) $zts, $zts ? 'ZTS' : 'NTS');
check('php_os is Linux', stripos(PHP_OS, 'Linux') === 0, PHP_OS);

/*
 * The "all SAPIs" build leaves the thread extension out (it rejects cgi/fpm),
 * so it is invoked with --no-pthreads and this script then asserts its absence.
 */
$expectPthreads = !in_array('--no-pthreads', isset($argv) ? $argv : array(), true);
$hasDs = PHP_VERSION_ID >= 70000;
$threadExt = PHP_VERSION_ID >= 80100 ? 'pmmpthread' : 'pthreads';

$extensions = array('igbinary', 'yaml', 'leveldb');
if ($hasDs) {
    $extensions[] = 'ds';
}
if ($expectPthreads) {
    $extensions[] = $threadExt;
}
foreach ($extensions as $ext) {
    check("extension $ext is loaded", extension_loaded($ext));
}

if ($expectPthreads) {
    if (PHP_VERSION_ID >= 80100) {
        check('pmmpthread Thread class exists', class_exists('pmmp\\thread\\Thread'));
        check('pmmpthread ThreadSafe class exists', class_exists('pmmp\\thread\\ThreadSafe'));
        check('pmmpthread ThreadSafeArray class exists', class_exists('pmmp\\thread\\ThreadSafeArray'));
    } else {
        check("$threadExt Thread class exists", class_exists('Thread'));
    }
} else {
    check("$threadExt is absent (cli-only extension)", !extension_loaded($threadExt));
}
if ($hasDs) {
    check('ds Ds\\Vector exists', class_exists('Ds\\Vector'));
} else {
    check('ds is absent (requires PHP 7+)', !extension_loaded('ds'));
}
check('leveldb LevelDB class exists', class_exists('LevelDB'));

if (function_exists('yaml_emit') && function_exists('yaml_parse')) {
    $value = array('static' => true, 'list' => array(1, 2, 3));
    $round = yaml_parse(yaml_emit($value));
    check('yaml round trip', $round === $value, var_export($round, true));
}

if (function_exists('igbinary_serialize')) {
    $value = array('ok' => 1, 'bin' => "\x00\xff");
    $round = igbinary_unserialize(igbinary_serialize($value));
    check('igbinary round trip', $round === $value);
}

if ($hasDs && class_exists('Ds\\Vector')) {
    $v = new Ds\Vector(array(1, 2, 3));
    $v->push(4);
    check('ds vector works', $v->count() === 4 && $v->last() === 4);
}

if (class_exists('LevelDB')) {
    check('leveldb ZLIB compression constant', defined('LEVELDB_ZLIB_COMPRESSION') && LEVELDB_ZLIB_COMPRESSION === 2);
    check('leveldb ZSTD compression constant', defined('LEVELDB_ZSTD_COMPRESSION') && LEVELDB_ZSTD_COMPRESSION === 3);
    check('leveldb ZLIB_RAW compression constant', defined('LEVELDB_ZLIB_RAW_COMPRESSION') && LEVELDB_ZLIB_RAW_COMPRESSION === 4);
    $dir = sys_get_temp_dir() . '/php-static-leveldb-' . getmypid();
    @mkdir($dir, 0700, true);
    try {
        $opts = array();
        if (defined('LEVELDB_ZLIB_COMPRESSION')) {
            $opts['compression'] = LEVELDB_ZLIB_COMPRESSION;
        }
        $db = new LevelDB($dir, $opts);
        $db->put('k', 'v');
        check('leveldb put/get', $db->get('k') === 'v');
        unset($db);
        if (defined('LEVELDB_ZLIB_COMPRESSION')) {
            $db = new LevelDB($dir);
            check('leveldb zlib reopen read', $db->get('k') === 'v');
            unset($db);
        }
    } catch (Exception $e) {
        check('leveldb put/get', false, $e->getMessage());
    }
    foreach (glob($dir . '/*') as $f) {
        @unlink($f);
    }
    @rmdir($dir);
}

echo $failures === 0 ? "\nall checks passed\n" : "\n$failures check(s) failed\n";
exit($failures === 0 ? 0 : 1);
