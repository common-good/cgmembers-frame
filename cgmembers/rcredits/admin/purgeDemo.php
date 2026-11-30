<?php
/**
 * @file
 * Delete the demo server's accounts that nobody has used for 7 days (see purgeDemoAccounts() in forms/cgpay/demo.inc for which ones).
 * Run daily by cron on the demo server, as the demo user, appending to a log:
 *   php purgeDemo.php [days] >> <log file> 2>&1
 * Prints one line per account: deleted, or not deleted and why.
 */
use CG\Web as w;

define('DRUPAL_ROOT', __DIR__ . '/../..');
require_once __DIR__ . '/../bootstrap.inc';
drupal_override_server_variables(['url' => 'http://localhost/', 'REQUEST_URI' => '/']);
drupal_bootstrap(DRUPAL_BOOTSTRAP_FULL);
if (!drupal_is_cli()) die("Command line only.\n");
if (!isDEMO) die("Demo server only.\n");
require_once R_ROOT . '/forms/cgpay/demo.inc';

$days = (int) ($argv[1] ?? 0) ?: w\DEMO_PURGE_DAYS;
$when = date('Y-m-d H:i');
$res = w\purgeDemoAccounts($days);
foreach ($res as [$uid, $nm, $err]) echo "$when " . ($err ? "NOT deleted $uid $nm: $err" : "deleted $uid $nm") . "\n";
if (!$res) echo "$when nothing to delete (unused for $days days)\n";
