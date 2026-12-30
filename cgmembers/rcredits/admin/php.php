<?php
/**
 * @file
 * Run PHP code from the command line, as the PHP window (forms/php.inc) does from a web page, with the same namespace aliases.
 * Run on the server's command line, as the environment's user, with the code as standard input:
 *   echo 'echo db\count("users");' | php php.php
 * Shows whatever the code prints, then any messages (for example from w\say). The exit code is 1 if the code fails.
 * Every run is logged in cgLogs/php-cli.log: the time and code before it runs, and the size of the result after.
 * On main and beta it refuses to run without --production.
 */
use CG\Web as w;

if (PHP_SAPI != 'cli') die("Command line only.\n");
define('DRUPAL_ROOT', __DIR__ . '/../..');
require_once __DIR__ . '/../bootstrap.inc';
drupal_override_server_variables(['url' => 'http://localhost/', 'REQUEST_URI' => '/']);
drupal_bootstrap(DRUPAL_BOOTSTRAP_FULL);
require_once R_ROOT . '/forms/php.inc';

function quit($msg) {fwrite(STDERR, "$msg\n"); exit(1);}

if (isPRODUCTION and !in_array('--production', $argv)) quit('This is a PRODUCTION server. If you mean it, add --production.');
if (!trim($code = stream_get_contents(STDIN))) quit('Give the PHP code as standard input.');
$code = preg_replace('/^\s*<\?php\s/', '', $code);

$logFlnm = LOG_DIR . 'php-cli.log';
if (!is_file($logFlnm) and touch($logFlnm)) chmod($logFlnm, 0600); // the code can hold private data
$log = function ($s) use ($logFlnm) {return file_put_contents($logFlnm, date('Y-m-d H:i:s') . ' [' . getmypid() . "] $s\n", FILE_APPEND);};
if (!$log("RUN:\n$code")) quit('Cannot write the log, so the code was not run.');

register_shutdown_function(function () use ($log) { // even if the code exits or dies
  $res = '';
  while (ob_get_level() and ($out = ob_get_clean()) !== FALSE) $res = $out . $res; // FALSE if the code made a buffer that can't be closed
  foreach (drupal_get_messages() as $type => $msgs) foreach ($msgs as $msg) {
    $res .= "\n[$type] " . htmlspecialchars_decode(strip_tags($msg), ENT_QUOTES);
  }
  $log('RESULT: ' . strlen($res) . ' bytes');
  echo trim($res) . "\n";
});

ob_start();
try {
  eval(w\phpUses() . $code);
} catch (\Throwable $e) {
  echo "\n" . get_class($e) . ': ' . $e->getMessage() . ' - line ' . $e->getLine() . "\n";
  exit(1);
}
