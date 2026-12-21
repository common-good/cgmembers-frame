<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Db as db;
use CG\Util as u;

require_once __DIR__ . '/token.inc';

/**
 * @file
 * Server-to-server: after a good sign-in in node with an older kind of password hash, store node's new argon2id hash of
 * the same password (node may not write the users table).
 *   POST {uid, old (the hash node checked), hash (the new one)} with X-CG-Internal-Token
 *   200 {ok} (false when the stored hash is no longer the old one, e.g. the password changed meanwhile); 400 a bad hash
 */
function cgpayRehash() {
  if (($in = appIn()) === FALSE) return;
  extract(just('uid old hash', $in, ''));
  if (!(int) $uid or !is_string($old) or $old === '' or !is_string($hash) or !u\starts($hash, '$argon2id$') or r\passStale($hash)) return exitJust(X_SYNTAX);
  u\loga('in', compact('uid'));
  return exitJson(['ok' => r\passRehash((int) $uid, $old, $hash)], X_OK);
}
