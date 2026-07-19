"""
config.py

Everything that varies between my laptop / a teammate's laptop / CI lives
here, pulled from environment variables (see .env.example). Nothing about
the database gets hardcoded anywhere else in the project.
"""

import os
from dataclasses import dataclass

from dotenv import load_dotenv

load_dotenv()


@dataclass(frozen=True)
class DBConfig:
    host: str
    port: int
    dbname: str
    user: str
    password: str

    @classmethod
    def from_env(cls):
        return cls(
            host=os.getenv("DB_HOST", "localhost"),
            port=int(os.getenv("DB_PORT", "5432")),
            dbname=os.getenv("DB_NAME", "precision_oncology"),
            user=os.getenv("DB_USER", "postgres"),
            password=os.getenv("DB_PASSWORD", ""),
        )


# Below this allele frequency a variant call is more likely noise than
# signal. 0.05 is a reasonable default for a demo but a real lab would
# tune this against their own sequencer's error rate.
MIN_SIGNAL_STRENGTH = float(os.getenv("MIN_SIGNAL_STRENGTH", "0.05"))
