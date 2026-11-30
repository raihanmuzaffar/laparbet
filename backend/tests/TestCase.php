<?php

namespace Tests;

use Illuminate\Foundation\Testing\RefreshDatabaseState;
use Illuminate\Foundation\Testing\TestCase as BaseTestCase;

abstract class TestCase extends BaseTestCase
{
    protected function setUp(): void
    {
        // The PostgreSQL suite targets a pre-migrated isolated database so the
        // tests never run migrate:fresh against any database. The migration
        // step is executed explicitly, with current_database() verification,
        // before the suite. SQLite runs keep the normal RefreshDatabase flow.
        if (
            getenv('DB_CONNECTION') === 'pgsql'
            && getenv('DB_DATABASE') === 'laparbet_courier_test'
        ) {
            RefreshDatabaseState::$migrated = true;
        }

        parent::setUp();
    }
}
