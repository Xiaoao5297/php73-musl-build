<?php
/*
 * Runtime checks for the static ZTS build.
 * Run with: php -n tests/verify.php
 */

$failures = 0;

function check(string $label, bool $ok, string $detail = ''): void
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
 * The "all SAPIs" build leaves pthreads out (it rejects cgi/fpm), so it is
 * invoked with --no-pthreads and this script then asserts its absence.
 */
$expectPthreads = !in_array('--no-pthreads', isset($argv) ? $argv : [], true);

$extensions = ['ds', 'igbinary', 'yaml', 'leveldb'];
if ($expectPthreads) {
    $extensions[] = 'pthreads';
}
foreach ($extensions as $ext) {
    check("extension $ext is loaded", extension_loaded($ext));
}

if ($expectPthreads) {
    check('pthreads Thread class exists', class_exists('Thread'));
} else {
    check('pthreads is absent (cli-only extension)', !extension_loaded('pthreads'));
}
check('ds Ds\\Vector exists', class_exists('Ds\\Vector'));
check('leveldb LevelDB class exists', class_exists('LevelDB'));

if (function_exists('yaml_emit') && function_exists('yaml_parse')) {
    $value = ['static' => true, 'list' => [1, 2, 3]];
    $round = yaml_parse(yaml_emit($value));
    check('yaml round trip', $round === $value, var_export($round, true));
}

if (function_exists('igbinary_serialize')) {
    $value = ['ok' => 1, 'bin' => "\x00\xff"];
    $round = igbinary_unserialize(igbinary_serialize($value));
    check('igbinary round trip', $round === $value);
}

if (class_exists('Ds\\Vector')) {
    $v = new Ds\Vector([1, 2, 3]);
    $v->push(4);
    check('ds vector works', $v->count() === 4 && $v->last() === 4);
}

if (class_exists('LevelDB')) {
    $dir = sys_get_temp_dir() . '/php-static-leveldb-' . getmypid();
    @mkdir($dir, 0700, true);
    try {
        $db = new LevelDB($dir);
        $db->put('k', 'v');
        check('leveldb put/get', $db->get('k') === 'v');
        unset($db);
    } catch (Throwable $e) {
        check('leveldb put/get', false, $e->getMessage());
    }
    foreach (glob($dir . '/*') as $f) {
        @unlink($f);
    }
    @rmdir($dir);
}

echo $failures === 0 ? "\nall checks passed\n" : "\n$failures check(s) failed\n";
exit($failures === 0 ? 0 : 1);
