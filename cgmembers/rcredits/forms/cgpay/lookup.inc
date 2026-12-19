<?php
namespace CG\Web;
use CG as r;
use CG\Db as db;
use CG\Util as u;

require_once __DIR__ . '/token.inc';

/**
 * @file
 * Identifier-lookup endpoint for node's sign-in (website and store app).
 *
 * The sign-in form lets the member type any of: account code (QID or short), email, name or phone number. PHP owns the
 * matching (appFind: r\loginString, including the encrypted-email path, then phone).
 *
 *   POST /cgpay/lookup with X-CG-Internal-Token: <shared secret>, body {identifier}
 *   200 {uid, ok, co, admin, mfa, strong, avoid} on a match:
 *     ok: the account may sign in at all; co: it is a company (companies sign in through their managers);
 *     mfa: it uses the emailed passcode; strong: its password must be an administrator's strong one (u\strongPass);
 *     avoid: the words that password must not lean on (u\pwAvoid)
 *   401 bad or missing shared secret, 400 missing identifier, 404 no match
 *
 * node then reads `users.pass` by uid and checks the password itself.
 */
function cgpayLookup() {
  if (($in = appIn()) === FALSE) return;
  u\loga('in', $in);
  $identifier = trim((string) nni($in, 'identifier'));
  if ($identifier === '') return exitJust(X_SYNTAX);

  if (!$uid = appFind($identifier) or !$a = r\acct($uid)) return exitJust(X_NOTFOUND);
  return exitJson(signinInfo($a), X_OK);
}

/**
 * Return what node's sign-in needs to know about the account (see the file header).
 */
function signinInfo($a) {
  return ['uid' => (int) $a->id, 'ok' => (bool) $a->ok, 'co' => (bool) $a->co, 'admin' => (bool) $a->admin, 'mfa' => (bool) $a->canMfa, 'strong' => (isPRODUCTION and $a->admin), 'avoid' => u\pwAvoid($a)];
}
