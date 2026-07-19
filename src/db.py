"""
db.py

Small wrapper around psycopg2 so nothing else in this project has to
import psycopg2 directly. Mostly did this so matcher.py / loader.py could
be tested with a plain fake object instead of needing a live database
running just to check the SQL logic.
"""

import logging
from contextlib import contextmanager

import psycopg2
import psycopg2.extras

from config import DBConfig

logger = logging.getLogger(__name__)


@contextmanager
def get_connection(config: DBConfig = None):
    config = config or DBConfig.from_env()
    conn = psycopg2.connect(
        host=config.host,
        port=config.port,
        dbname=config.dbname,
        user=config.user,
        password=config.password,
    )
    try:
        yield conn
        conn.commit()
    except Exception:
        conn.rollback()
        logger.exception("Something went wrong mid-transaction, rolled back.")
        raise
    finally:
        conn.close()


def dict_cursor(conn):
    """Cursor that hands back dict rows instead of tuples -- easier to read
    when you're poking around in a REPL."""
    return conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor)
