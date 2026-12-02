"""
services/notification_service.py — FCM push notifications via Firebase Admin SDK.

Initialises with credentials.Certificate() from FIREBASE_SERVICE_ACCOUNT_JSON.
If credential is missing/invalid: logs a warning and disables push gracefully
(does NOT crash app startup).

Per-athlete error isolation: one bad FCM token never crashes the batch send.
"""

from __future__ import annotations

import logging
from typing import Optional

from app.db.postgres import PostgresDB

from app.core.config import settings
from app.repositories.athlete_repo import AthleteRepository

logger = logging.getLogger(__name__)

# Firebase is optional — guarded at import and init time
_firebase_app = None
_messaging = None


def init_firebase() -> bool:
    """
    Initialise Firebase Admin SDK.  Returns True if successful.

    Call once at app startup.  If credentials are missing or invalid,
    logs a warning and returns False (push notifications disabled).
    """
    global _firebase_app, _messaging

    creds_dict = settings.firebase_credentials
    if creds_dict is None:
        logger.warning(
            "FIREBASE_SERVICE_ACCOUNT_JSON not set or invalid. "
            "Push notifications are DISABLED."
        )
        return False

    try:
        import firebase_admin
        from firebase_admin import credentials, messaging

        cred = credentials.Certificate(creds_dict)
        _firebase_app = firebase_admin.initialize_app(cred)
        _messaging = messaging
        logger.info("Firebase Admin SDK initialised successfully.")
        return True
    except Exception:
        logger.exception(
            "Failed to initialise Firebase Admin SDK. "
            "Push notifications are DISABLED."
        )
        return False


class NotificationService:
    def __init__(self, db: PostgresDB):
        self.athlete_repo = AthleteRepository(db)

    async def send_push_to_athlete(
        self,
        athlete_id: str,
        title: str,
        body: str,
    ) -> bool:
        """
        Send a push notification to a single athlete.

        Fails silently (logs error, returns False) — never crashes.
        """
        if _messaging is None:
            logger.debug("FCM disabled — skipping push for athlete %s", athlete_id)
            return False

        try:
            athlete = await self.athlete_repo.find_by_id(athlete_id)
            if athlete is None:
                logger.warning("Athlete %s not found for push", athlete_id)
                return False

            token = athlete.get("fcm_device_token")
            if not token:
                logger.debug("No FCM token for athlete %s", athlete_id)
                return False

            message = _messaging.Message(
                notification=_messaging.Notification(title=title, body=body),
                token=token,
            )
            response = _messaging.send(message)
            logger.info("FCM sent to athlete %s: %s", athlete_id, response)
            return True

        except Exception:
            # Per-athlete error isolation — log and continue
            logger.exception(
                "FCM push failed for athlete %s (non-fatal)", athlete_id
            )
            return False

    async def send_daily_exercise_reminders(self) -> dict:
        """
        Send exercise reminder pushes to all athletes with FCM tokens.

        Error in one athlete does NOT affect others.
        Returns a summary of results.
        """
        if _messaging is None:
            logger.info("FCM disabled — skipping daily reminders")
            return {"sent": 0, "failed": 0, "skipped_no_token": 0}

        athletes = await self.athlete_repo.get_athletes_with_fcm_tokens()
        sent = 0
        failed = 0

        for athlete in athletes:
            athlete_id = str(athlete["_id"])
            success = await self.send_push_to_athlete(
                athlete_id,
                title="Time for your exercises! 💪",
                body="Don't forget today's ACL rehab exercises. Stay consistent!",
            )
            if success:
                sent += 1
            else:
                failed += 1

        logger.info(
            "Daily reminders: sent=%d, failed=%d, total=%d",
            sent, failed, len(athletes),
        )
        return {"sent": sent, "failed": failed, "total": len(athletes)}
