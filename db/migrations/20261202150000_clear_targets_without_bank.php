<?php

use Phinx\Migration\AbstractMigration;
use Phinx\Db\Adapter\MysqlAdapter as phx;

require_once __DIR__ . '/util.inc';

class ClearTargetsWithoutBank extends AbstractMigration {
  public function up() {
    // One-time data fix: personal accounts with no bank keep a target balance (minimum) and Save Weekly from an earlier bank connection, and no screen could clear them.
    // Companies are left alone (investment clubs keep their expense reserve in minimum), and so are joint accounts and accounts with a sweep rule (it keeps minimum in the account).
    // flags bit 6 is B_CO; risks bit 3 is K_HASBANK.
    $this->execute("
      UPDATE users SET minimum=0, saveWeekly=0
      WHERE (minimum<>0 OR saveWeekly<>0) AND uid>0 AND NOT flags&(1<<6) AND NOT risks&(1<<3) AND NOT IFNULL(jid, 0)
      AND uid NOT IN (SELECT `from` FROM tx_timed WHERE amount IS NULL AND `from` IS NOT NULL)
    ");
  }
}
