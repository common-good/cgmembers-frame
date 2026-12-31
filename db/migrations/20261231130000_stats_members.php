<?php

use Phinx\Migration\AbstractMigration;
use Phinx\Db\Adapter\MysqlAdapter as phx;

require_once __DIR__ . '/util.inc';

class StatsMembers extends AbstractMigration {
  public function up() {
    $t = $this->table('r_stats');
    foreach (ray('conx conxLocal patronage roundups crumbs') as $k) $t->removeColumn($k);
    $t->update();

    $int = function($after, $comment) {return ray('length default null after comment', phx::INT_MEDIUM, 0, FALSE, $after, $comment);};
    $amt = function($after, $comment) {return ray('precision scale default null after comment', 11, 2, 0, FALSE, $after, $comment);};
    $t = $this->table('r_stats');
    $t->addColumn('closed', 'integer', $int('newbs', 'number of accounts that were open once and are not anymore'))
      ->addColumn('joined', 'integer', $int('closed', 'number of accounts opened in the past 30 days'))
      ->addColumn('started', 'integer', $int('joined', 'number of accounts opened 30 to 60 days ago that made or received a payment within 30 days of opening'))
      ->addColumn('kept', 'decimal', $amt('aCos', 'percentage of the accounts active a year ago that are active now'))
      ->addColumn('top10', 'decimal', $amt('botN', 'total of the ten largest balances'))
      ->addColumn('orgs', 'integer', $int('top10', 'number of sponsored organizations'))
      ->addColumn('orgBals', 'decimal', $amt('orgs', 'total balance of sponsored organizations'))
      ->update();
    $this->execute("ALTER TABLE r_stats CHANGE newbs newbs MEDIUMINT(9) NOT NULL DEFAULT 0 COMMENT 'number of accounts begun in the past year and not opened yet'");
  }

  public function down() {
    $t = $this->table('r_stats');
    foreach (ray('closed joined started kept top10 orgs orgBals') as $k) $t->removeColumn($k);
    foreach (ray('conx conxLocal patronage roundups crumbs') as $k) $t->addColumn($k, 'decimal', ray('precision scale default null', 11, 2, 0, FALSE));
    $t->update();
  }
}
