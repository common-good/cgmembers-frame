<?php

use Phinx\Migration\AbstractMigration;
use Phinx\Db\Adapter\MysqlAdapter as phx;

require_once __DIR__ . '/util.inc';

class RepeatDeletions extends AbstractMigration {
  public function up() {
    // like the other x_ tables, let an account be deleted, recovered, and deleted again (deleted cannot be NULL in a primary key)
    foreach (ray('x_company x_shout') as $tnm) {
      $this->execute("UPDATE `$tnm` SET deleted=0 WHERE deleted IS NULL");
      $this->execute("ALTER TABLE `$tnm` CHANGE `deleted` `deleted` BIGINT NOT NULL DEFAULT 0 COMMENT 'Unixtime record was deleted', DROP PRIMARY KEY, ADD PRIMARY KEY (`uid`,`deleted`)");
    }
    if ($this->table('x_shout')->hasIndexByName('uid')) $this->execute('ALTER TABLE x_shout DROP INDEX `uid`');
  }
}
