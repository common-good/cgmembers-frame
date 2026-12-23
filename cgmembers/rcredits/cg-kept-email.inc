<?php
namespace CG;
use CG as r;
use CG\Util as u;
use CG\Web as w;
use CG\Testing as t;

/**
 * @file
 * test and dev send no email: rMail() keeps each message here instead (KEEPS_EMAIL), and node's Show email page lists them.
 * They are files, not table rows, so a message outlives a rollback of the transaction it was sent in, and a copy of the database takes none along.
 */
const KEPT_EMAILS = 50; // how many to keep
const SHOWN_EMAILS = 20; // how many the Show email page gets

function keptEmailDir() {return LOG_DIR . (test() ? 'EmailTest' : 'Email');} // the feature tests' messages do not crowd out real ones
function keptEmailFiles() {return glob(keptEmailDir() . '/*.json') ?: [];} // oldest first: the name starts with the time

/**
 * Keep a message that would have been sent ($m: to, cc, also, reply, subject, body, files), and forget the oldest ones.
 */
function keepEmail($m) {
  if (!KEEPS_EMAIL) return FALSE;
  if (!is_dir($dir = keptEmailDir())) @mkdir($dir, 0775, TRUE);
  $id = sprintf('%.6F-%s', microtime(TRUE), bin2hex(random_bytes(4)));
  $ok = file_put_contents("$dir/$id.tmp", json_encode(compact('id') + ['time' => now()] + $m, JSON_INVALID_UTF8_SUBSTITUTE)) and rename("$dir/$id.tmp", "$dir/$id.json"); // whole or not at all, for a reader at the same moment
  foreach (array_slice(keptEmailFiles(), 0, -KEPT_EMAILS) as $f) @unlink($f); // another request may have just removed it
  return $ok;
}

/**
 * Return the newest messages kept, newest first.
 */
function keptEmails($n = SHOWN_EMAILS) {
  if (!KEEPS_EMAIL) return [];
  foreach (array_reverse(array_slice(keptEmailFiles(), -$n)) as $f) if ($m = json_decode((string) @file_get_contents($f), TRUE)) $res[] = $m;
  return $res ?? [];
}
