<?php

use Phinx\Migration\AbstractMigration;
use Phinx\Db\Adapter\MysqlAdapter as phx;

require_once __DIR__ . '/util.inc';

class SigninCodes extends AbstractMigration {
  public function up() {
    $t = $this->table('signin_codes', ray('id comment', TRUE, 'passcodes emailed at sign-in (the second step); only hashes of the handle and the code are kept'));
    $t->addColumn('uid', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'record ID of the member signing in'));
    $t->addColumn('handleHash', 'string', ray('length null comment', 64, FALSE, 'sha256 of the random handle the first step answered with'));
    $t->addColumn('codeHash', 'string', ray('length null comment', 64, FALSE, 'sha256 of the emailed passcode'));
    $t->addColumn('expires', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'date/time the passcode stops working'));
    $t->addColumn('tries', 'integer', ray('length null default comment', phx::INT_TINY, FALSE, 0, 'wrong passcodes given for this handle'));
    $t->addColumn('ctx', 'text', ray('null comment', TRUE, 'JSON: what the sign-in continues with (the web page to go to, or the app device label, deviceKey hash and account to act for)'));
    $t->addColumn('created', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'date/time the passcode was sent'));
    $t->addColumn('usedAt', 'integer', ray('length null comment', phx::INT_BIG, TRUE, 'date/time the passcode signed in (each works once)'));
    $t->addIndex(['handleHash'], ['unique' => TRUE]);
    $t->addIndex(['uid']);
    $t->create();

    $this->table('device_trust')->addColumn('lastUsed', 'integer', ray('length null after comment', phx::INT_BIG, TRUE, 'created', 'date/time the trust last skipped a passcode'))->update();
  }

  public function down() {
    $this->table('signin_codes')->drop()->save();
    $this->table('device_trust')->removeColumn('lastUsed')->update();
  }
}
