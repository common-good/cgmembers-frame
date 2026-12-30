<?php
/**
 * @file
 * Replace all personal data in this server's database (see anonymize.inc). Staging or a developer's own machine only.
 * Run on the server's command line, as the environment's user:
 *   php anonymize.php go     anonymize, then check; the site is down until the check passes
 *   php anonymize.php empty  just list the tables that get emptied, so a dump of production can leave out their data
 * Exits with status 1 if anything personal may be left.
 */
define('DRUPAL_ROOT', __DIR__ . '/../..');
require_once __DIR__ . '/../bootstrap.inc';
drupal_override_server_variables(['url' => 'http://localhost/', 'REQUEST_URI' => '/']);
drupal_bootstrap(DRUPAL_BOOTSTRAP_FULL);
if (!drupal_is_cli()) die("Command line only.\n");
require_once R_ROOT . '/admin/admin.inc';
require_once R_ROOT . '/admin/anonymize.inc';

$op = $argv[1] ?? '';
if ($op == 'empty') die(str_replace(' ', "\n", CG\Admin\ANON_EMPTY) . "\n");
if ($op != 'go') die("usage: php anonymize.php go|empty\n");
$errs = CG\Admin\anonymize(function ($s) {echo date('H:i:s') . " $s\n";});
echo $errs ? ("NOT DONE" . (CG\up() ? '' : ' (the site stays down until this succeeds)') . ". Problems:\n  " . join("\n  ", $errs) . "\n") : "Done: nothing personal found. Everyone's password is now \"" . CG\Admin\ANON_PASS . "\" (administrators: testAdminPass in the config, if set).\n";
exit($errs ? 1 : 0);
