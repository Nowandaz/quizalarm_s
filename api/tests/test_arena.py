"""Arena squad endpoints against a fake Supabase RPC layer (no network)."""

import json
import uuid
from datetime import datetime, timedelta, timezone

import httpx
import pytest
from fastapi.testclient import TestClient

from app.arena import grade_answer
from app.config import Settings
from app.main import create_app
from tests.test_api import World, auth

SETTINGS = Settings("https://db.test", "public-key", "secret-key")
U1 = "00000000-0000-0000-0000-000000000001"
U2 = "00000000-0000-0000-0000-000000000002"
U3 = "00000000-0000-0000-0000-000000000003"
QUESTIONS = [
    {"id": "q-saq", "type": "saq", "text": "Drug of choice for anaphylaxis?",
     "options": [], "answer": "Adrenaline", "alt_answers": ["Epinephrine"],
     "explanation": "It reverses the reaction."},
    {"id": "q-mcq", "type": "mcq", "text": "Which is a beta blocker?",
     "options": ["Atenolol", "Atropine", "Digoxin", "Heparin", "Aspirin"],
     "answer": "Atenolol", "alt_answers": [], "explanation": "It blocks beta-1."},
]


class ArenaWorld(World):
    def __init__(self):
        super().__init__()
        self.tokens = {"good": U1, "rich": U2, "other": U3}
        self.profiles = {
            U1: {"plan": "free", "plan_expires_at": None, "tier": "", "display_name": "Ama",
                 "username": "ama_1", "role": ""},
            U2: {"plan": "premium", "plan_expires_at": None, "tier": "pro", "display_name": "Bora",
                 "username": "bora_2", "role": ""},
            U3: {"plan": "free", "plan_expires_at": None, "tier": "", "display_name": "Kofi",
                 "username": None, "role": ""},
        }
        self.squads: dict[str, dict] = {}
        self.members: dict[str, dict[str, str]] = {}
        self.challenges: dict[str, dict] = {}
        self.plays: dict[tuple[str, str], dict] = {}
        self.answers: dict[tuple[str, str], list[dict]] = {}
        self.notices: list[dict] = []
        self.blocks: set[tuple[str, str]] = set()
        self.reports: list[dict] = []
        self.rooms: dict[str, dict] = {}
        self.room_attempts: dict[str, list[dict]] = {}
        self.room_answers: dict[tuple[str, str], list[dict]] = {}
        self.messages: list[dict] = []
        self.next_room_code = 0
        self.rpc_calls: list[tuple[str, dict]] = []
        self.broadcasts: list[dict] = []
        self.broadcast_headers: list[dict] = []
        self.broadcast_status = 200
        self.next_code = 0
        self.clock = datetime.now(timezone.utc)

    # ----------------------------------------------------------- helpers
    def name(self, user_id: str) -> str:
        return self.profiles[user_id]["display_name"]

    def fail(self, code: str, message: str) -> httpx.Response:
        return httpx.Response(400, json={"code": code, "message": message})

    def advance(self, seconds: float) -> None:
        self.clock += timedelta(seconds=seconds)

    def _now(self) -> datetime:
        return self.clock

    def _iso(self, dt: datetime | None = None) -> str:
        return (dt or self._now()).isoformat()

    @staticmethod
    def _parse(value) -> datetime | None:
        if not isinstance(value, str):
            return None
        try:
            return datetime.fromisoformat(value)
        except ValueError:
            return None

    def _sync_room(self, room: dict) -> None:
        """Mirror the server's get-ready countdown and five-second hold."""
        if room["status"] != "playing":
            return
        now = self._now()
        if room["current_index"] < 1:
            starts = self._parse(room.get("starts_at"))
            if starts is not None and now < starts:
                return
            room["current_index"] = 1
            room["question_started_at"] = self._iso(now)
            room["question_deadline"] = self._iso(
                now + timedelta(seconds=room["seconds_per_question"]))
            room["expires_at"] = self._iso(
                now + timedelta(seconds=room["question_count"] *
                                  (room["seconds_per_question"] + 6)))
        while room["status"] == "playing":
            active = [u for u, m in room["members"].items() if m["left_at"] is None]
            at_pos = [
                (u, a) for u in active
                for a in self.room_answers.get((room["id"], u), [])
                if a["position"] == room["current_index"]
            ]
            latest = max((self._parse(a["answered_at"]) for _, a in at_pos
                          if self._parse(a["answered_at"]) is not None), default=None)
            all_answered = bool(active) and len(at_pos) == len(active)
            if all_answered:
                if latest is None or now < latest + timedelta(seconds=5):
                    return
            else:
                deadline = self._parse(room.get("question_deadline"))
                if deadline is not None and now <= deadline + timedelta(seconds=1):
                    return
                if latest is not None and now < latest + timedelta(seconds=5):
                    return
            if room["current_index"] >= room["question_count"]:
                room["status"] = "finished"
                room["finished_at"] = self._iso(now)
                return
            room["current_index"] += 1
            room["question_started_at"] = self._iso(now)
            room["question_deadline"] = self._iso(
                now + timedelta(seconds=room["seconds_per_question"]))
            remaining = room["question_count"] - room["current_index"] + 1
            room["expires_at"] = self._iso(
                now + timedelta(seconds=remaining *
                                  (room["seconds_per_question"] + 6)))

    def challenge_json(self, challenge: dict, viewer: str) -> dict:
        play = self.plays.get((challenge["id"], viewer))
        return {
            "id": challenge["id"], "squad_id": challenge["squad_id"],
            "status": challenge["status"], "question_count": challenge["question_count"],
            "deadline": challenge["deadline"], "uses_premium": False,
            "created_at": challenge["created_at"], "decided_at": challenge.get("decided_at"),
            "closed_at": None, "proposed_by": challenge["proposed_by"],
            "proposed_by_name": self.name(challenge["proposed_by"]),
            "approved_by": challenge.get("approved_by"), "approved_by_name": "",
            "playable": challenge["status"] == "open",
            "topics": [{"id": "arena-tg", "name": "Arena Starter"}],
            "play": None if play is None else {k: play[k] for k in (
                "status", "score", "correct_count", "answered_count", "total_time_ms",
                "started_at", "finished_at")},
            "finished_players": sum(1 for (cid, _), p in self.plays.items()
                                    if cid == challenge["id"] and p["status"] == "finished"),
        }

    def squad_json(self, squad_id: str, viewer: str) -> dict:
        s = self.squads[squad_id]
        members = self.members[squad_id]
        return {
            "squad": {
                "id": squad_id, "name": s["name"], "owner_id": s["owner_id"],
                "owner_name": self.name(s["owner_id"]), "invite_code": s["invite_code"],
                "share_url": f"https://brainoclock.onrender.com/join.html?squad={s['invite_code']}",
                "ranking_stats": s["ranking_stats"], "is_owner": s["owner_id"] == viewer,
                "is_admin": self.profiles[viewer].get("role") == "admin",
                "your_role": members[viewer], "member_count": len(members),
                "created_at": s["created_at"], "updated_at": s["updated_at"],
            },
            "members": [
                {"user_id": u, "display_name": self.name(u), "role": r,
                 "joined_at": s["created_at"], "is_you": u == viewer}
                for u, r in members.items()
            ],
            "pending_proposals": [
                self.challenge_json(c, viewer) for c in self.challenges.values()
                if c["squad_id"] == squad_id and c["status"] == "pending"
                and s["owner_id"] == viewer
            ],
            "my_pending": [
                self.challenge_json(c, viewer) for c in self.challenges.values()
                if c["squad_id"] == squad_id and c["status"] == "pending"
                and c["proposed_by"] == viewer
            ],
            "open_challenges": sum(1 for c in self.challenges.values()
                                   if c["squad_id"] == squad_id and c["status"] == "open"),
            "unread_notices": sum(1 for n in self.notices
                                  if n["user_id"] == viewer and n["read_at"] is None),
        }

    # ---------------------------------------------------------- live rooms
    def room_state(self, room_id: str, viewer: str) -> dict:
        r = self.rooms[room_id]
        self._sync_room(r)
        ended = r["status"] in ("finished", "cancelled", "expired")
        show = ended or r["reveal_mode"] == "each"
        mine = r["members"].get(viewer, {})
        answers = self.room_answers.get((room_id, viewer), [])
        live_q = r["status"] == "playing" and r["current_index"] >= 1
        answered_current = live_q and any(
            a["position"] == r["current_index"] for a in answers)
        players = []
        for uid, m in r["members"].items():
            row = {
                "user_id": uid, "display_name": self.name(uid),
                "is_host": uid == r["host_id"], "is_you": uid == viewer,
                "joined_at": "now", "left": m["left_at"] is not None,
                "answered_current": live_q and any(
                    a["position"] == r["current_index"]
                    for a in self.room_answers.get((room_id, uid), [])),
            }
            if show:
                row.update(score=m["score"], correct_count=m["correct_count"],
                           answered_count=m["answered_count"],
                           total_time_ms=m["total_time_ms"])
            players.append(row)
        question = None
        your_answer = None
        if (live_q and mine.get("left_at") is None
                and not answered_current):
            q = r["questions"][r["current_index"] - 1]
            question = {"position": r["current_index"], "id": q["id"],
                        "type": q["type"], "text": q["text"],
                        "options": q["options"], "image_path": ""}
        elif (live_q and mine.get("left_at") is None
              and answered_current):
            a = next(a for a in answers if a["position"] == r["current_index"])
            q = r["questions"][a["position"] - 1]
            your_answer = {"position": a["position"], "question_id": a["question_id"],
                           "answered_at": a["answered_at"], "submitted": True}
            if show:
                your_answer.update({
                    "answer": a["answer"], "correct": a["correct"],
                    "elapsed_ms": a["elapsed_ms"], "points": a["points"],
                    "correct_answer": q["answer"],
                    "alt_answers": q["alt_answers"],
                    "explanation": q["explanation"]})
        results = []
        if ended:
            rows = list(r["members"].items())
            for uid, m in rows:
                greater = sum(1 for _, o in rows if o["score"] > m["score"])
                results.append({
                    "rank": 1 + greater, "user_id": uid,
                    "display_name": self.name(uid), "is_you": uid == viewer,
                    "score": m["score"], "correct_count": m["correct_count"],
                    "answered_count": m["answered_count"],
                    "total_time_ms": m["total_time_ms"],
                    "left": m["left_at"] is not None,
                })
            results.sort(key=lambda x: (-x["score"], x["total_time_ms"],
                                        x["display_name"].lower(), x["user_id"]))
        room = {
            "id": room_id, "code": r["code"], "name": r.get("name", "Arena room"),
            "share_url": f"https://brainoclock.onrender.com/join.html?room={r['code']}",
            "host_id": r["host_id"],
            "host_name": self.name(r["host_id"]), "status": r["status"],
            "question_count": r["question_count"],
            "seconds_per_question": r["seconds_per_question"],
            "reveal_mode": r["reveal_mode"], "uses_premium": r["uses_premium"],
            "current_index": r["current_index"],
            "attempt": r.get("attempt", 1),
            "starts_at": r.get("starts_at"),
            "question_started_at": r.get("question_started_at"),
            "question_deadline": r.get("question_deadline"),
            "expires_at": r["expires_at"], "started_at": r["started_at"],
            "finished_at": r["finished_at"], "created_at": r["created_at"],
            "topics": list(r.get("topics") or []),
            "units": list(r.get("units") or []),
            "is_host": r["host_id"] == viewer, "server_time": "now",
        }
        you = None
        if mine:
            you = {"user_id": viewer, "left": mine["left_at"] is not None,
                   "answered_current": answered_current}
            if show:
                you.update(score=mine["score"], correct_count=mine["correct_count"],
                           answered_count=mine["answered_count"],
                           total_time_ms=mine["total_time_ms"])
        return {"room": room, "players": players, "you": you,
                "question": question, "your_answer": your_answer,
                "results": results}

    def room_key(self, room_id: str, position: int) -> dict:
        q = self.rooms[room_id]["questions"][position - 1]
        return {"question_id": q["id"], "type": q["type"], "answer": q["answer"],
                "alt_answers": q["alt_answers"], "explanation": q["explanation"]}

    def answer_result(self, room_id: str, actor: str, a: dict) -> dict:
        r = self.rooms[room_id]
        q = next(q for q in r["questions"] if q["id"] == a["question_id"])
        return {
            "reveal_mode": r["reveal_mode"], "room_status": r["status"],
            "finished": r["status"] in ("finished", "cancelled", "expired"),
            "answer": {"position": a["position"], "question_id": a["question_id"],
                       "answered_at": a["answered_at"], "submitted": True,
                       "answer": a["answer"], "correct": a["correct"],
                       "elapsed_ms": a["elapsed_ms"], "points": a["points"],
                       "correct_answer": q["answer"],
                       "alt_answers": q["alt_answers"],
                       "explanation": q["explanation"]},
        }

    def archive_room(self, room: dict) -> dict:
        archived = {
            "id": str(uuid.uuid4()), "room_id": room["id"],
            "attempt": room.get("attempt", 1),
            "code": room["code"], "name": room.get("name", "Arena room"),
            "host_id": room["host_id"], "status": room["status"],
            "question_count": room["question_count"],
            "seconds_per_question": room["seconds_per_question"],
            "reveal_mode": room["reveal_mode"],
            "uses_premium": room["uses_premium"],
            "current_index": room["current_index"],
            "starts_at": room.get("starts_at"),
            "question_started_at": room.get("question_started_at"),
            "question_deadline": room.get("question_deadline"),
            "expires_at": room["expires_at"], "started_at": room["started_at"],
            "finished_at": room["finished_at"], "created_at": room["created_at"],
            "topics": list(room.get("topics") or []),
            "units": list(room.get("units") or []),
            "questions": [dict(q) for q in room["questions"]],
            "members": {uid: dict(m) for uid, m in room["members"].items()},
            "answers": {
                uid: [dict(a) for a in self.room_answers.get((room["id"], uid), [])]
                for uid in room["members"]},
        }
        self.room_attempts.setdefault(room["id"], []).append(archived)
        return archived

    def attempt_history_row(self, a: dict, actor: str) -> dict | None:
        m = a["members"].get(actor)
        if m is None:
            return None
        ended = a["status"] in ("finished", "cancelled", "expired")
        return {
            "kind": "room", "id": a["id"], "room_id": a["room_id"],
            "attempt_id": a["id"], "attempt": a["attempt"],
            "code": a["code"], "name": a["name"], "status": a["status"],
            "host_id": a["host_id"], "host_name": self.name(a["host_id"]),
            "question_count": a["question_count"],
            "seconds_per_question": a["seconds_per_question"],
            "reveal_mode": a["reveal_mode"],
            "player_count": sum(1 for x in a["members"].values()
                                if x["left_at"] is None),
            "your_score": m["score"], "your_correct": m["correct_count"],
            "your_answered": m["answered_count"],
            "your_time_ms": m["total_time_ms"],
            "joined_at": "now", "left": m["left_at"] is not None,
            "created_at": a["created_at"], "started_at": a["started_at"],
            "finished_at": a["finished_at"], "can_review": ended,
        }

    def attempt_review(self, a: dict, actor: str) -> dict:
        players = []
        for uid, m in a["members"].items():
            players.append({
                "user_id": uid, "display_name": self.name(uid),
                "is_host": uid == a["host_id"], "is_you": uid == actor,
                "joined_at": "now", "left": m["left_at"] is not None,
                "answered_current": False, "score": m["score"],
                "correct_count": m["correct_count"],
                "answered_count": m["answered_count"],
                "total_time_ms": m["total_time_ms"],
            })
        rows = list(a["members"].items())
        results = []
        for uid, m in rows:
            greater = sum(1 for _, o in rows if o["score"] > m["score"])
            results.append({
                "rank": 1 + greater, "user_id": uid,
                "display_name": self.name(uid), "is_you": uid == actor,
                "score": m["score"], "correct_count": m["correct_count"],
                "answered_count": m["answered_count"],
                "total_time_ms": m["total_time_ms"],
                "left": m["left_at"] is not None,
            })
        results.sort(key=lambda x: (-x["score"], x["total_time_ms"],
                                    x["display_name"].lower(), x["user_id"]))
        answers = {x["position"]: x for x in a["answers"].get(actor, [])}
        questions = []
        for idx, q in enumerate(a["questions"], 1):
            ans = answers.get(idx)
            questions.append({
                "position": idx, "id": q["id"], "type": q["type"],
                "text": q["text"], "options": q["options"], "image_path": "",
                "correct_answer": q["answer"], "alt_answers": q["alt_answers"],
                "explanation": q["explanation"],
                "your_answer": None if ans is None else {
                    "answer": ans["answer"], "correct": ans["correct"],
                    "elapsed_ms": ans["elapsed_ms"], "points": ans["points"],
                    "answered_at": ans["answered_at"]},
            })
        mine = a["members"][actor]
        room = {
            "id": a["room_id"], "attempt_id": a["id"], "attempt": a["attempt"],
            "code": a["code"], "name": a["name"],
            "share_url": f"https://brainoclock.onrender.com/join.html?room={a['code']}",
            "host_id": a["host_id"], "host_name": self.name(a["host_id"]),
            "status": a["status"], "question_count": a["question_count"],
            "seconds_per_question": a["seconds_per_question"],
            "reveal_mode": a["reveal_mode"], "uses_premium": a["uses_premium"],
            "current_index": a["current_index"], "starts_at": a["starts_at"],
            "question_started_at": a["question_started_at"],
            "question_deadline": a["question_deadline"],
            "expires_at": a["expires_at"], "started_at": a["started_at"],
            "finished_at": a["finished_at"], "created_at": a["created_at"],
            "topics": a["topics"], "units": a["units"],
            "is_host": a["host_id"] == actor, "server_time": "now",
        }
        you = {"user_id": actor, "left": mine["left_at"] is not None,
               "answered_current": False, "score": mine["score"],
               "correct_count": mine["correct_count"],
               "answered_count": mine["answered_count"],
               "total_time_ms": mine["total_time_ms"]}
        return {"room": room, "players": players, "you": you,
                "question": None, "your_answer": None, "results": results,
                "questions": questions}

    def message_json(self, m: dict, viewer: str, can_delete: bool) -> dict:
        return {"id": m["id"], "squad_id": m["squad_id"], "user_id": m["user_id"],
                "display_name": self.name(m["user_id"]),
                "is_you": m["user_id"] == viewer, "body": m["body"],
                "created_at": m["created_at"], "can_delete": can_delete}

    # --------------------------------------------------------------- rpcs
    def rpc(self, name: str, body: dict) -> httpx.Response:
        self.rpc_calls.append((name, body))
        actor = body.get("actor")
        if name == "arena_status":
            paid = self.profiles[actor]["plan"] == "premium"
            units = paid and self.profiles[actor].get("tier") != "basic"
            return httpx.Response(200, json={
                "can_host": paid, "premium_questions": units,
                "username": self.profiles[actor].get("username"),
                "room_max_players": 10, "max_live_rooms": 15, "lobby_minutes": 30,
                "retention_minutes": 30, "finished_room_hours": 24,
                "max_questions": 20, "min_seconds": 5,
                "max_seconds": 120, "squad_max_members": 30, "squad_min_answers": 10,
                "timezone": "Africa/Nairobi", "code_alphabet": "ACDEFHJKMNPRTUVWXY34679"})

        if name == "arena_set_username":
            clean = (body.get("new_username") or "").strip()
            import re
            if not re.fullmatch(r"[A-Za-z0-9_]{3,20}", clean):
                return self.fail("23514", "Username must be 3 to 20 letters, numbers or underscores.")
            if any(u != actor and p.get("username") and p["username"].lower() == clean.lower()
                   for u, p in self.profiles.items()):
                return self.fail("23505", "That username is already taken.")
            self.profiles[actor]["username"] = clean
            return httpx.Response(200, json={"username": clean})

        if name == "arena_history":
            room_rows = []
            for rid, attempts in self.room_attempts.items():
                for a in attempts:
                    row = self.attempt_history_row(a, actor)
                    if row is not None:
                        room_rows.append(row)
            for rid, r in self.rooms.items():
                m = r["members"].get(actor)
                if not m:
                    continue
                ended = r["status"] in ("finished", "cancelled", "expired")
                room_rows.append({
                    "kind": "room", "id": rid, "room_id": rid,
                    "attempt_id": None, "attempt": r.get("attempt", 1),
                    "code": r["code"],
                    "name": r.get("name", "Arena room"), "status": r["status"],
                    "host_id": r["host_id"], "host_name": self.name(r["host_id"]),
                    "question_count": r["question_count"],
                    "seconds_per_question": r["seconds_per_question"],
                    "reveal_mode": r["reveal_mode"],
                    "player_count": sum(1 for x in r["members"].values() if x["left_at"] is None),
                    "your_score": m["score"], "your_correct": m["correct_count"],
                    "your_answered": m["answered_count"], "your_time_ms": m["total_time_ms"],
                    "joined_at": "now", "left": m["left_at"] is not None,
                    "created_at": r["created_at"], "started_at": r["started_at"],
                    "finished_at": r["finished_at"], "can_review": ended})
            room_rows.sort(key=lambda x: x.get("finished_at") or x.get("started_at")
                           or x["created_at"], reverse=True)
            challenge_rows = []
            for (cid, uid), play in self.plays.items():
                if uid != actor:
                    continue
                c = self.challenges[cid]
                s = self.squads[c["squad_id"]]
                challenge_rows.append({
                    "kind": "challenge", "id": play["id"], "challenge_id": cid,
                    "squad_id": c["squad_id"], "squad_name": s["name"],
                    "status": play["status"], "challenge_status": c["status"],
                    "question_count": c["question_count"], "score": play["score"],
                    "correct_count": play["correct_count"],
                    "answered_count": play["answered_count"],
                    "total_time_ms": play["total_time_ms"],
                    "started_at": play["started_at"], "finished_at": play["finished_at"],
                    "deadline": c["deadline"],
                    "can_review": play["status"] in ("finished", "expired")})
            return httpx.Response(200, json={"rooms": room_rows,
                                             "challenges": challenge_rows})

        if name == "arena_list_squads":
            rows = [self.squad_json(sid, actor)["squad"] for sid, m in self.members.items()
                    if actor in m]
            return httpx.Response(200, json={"squads": rows})

        if name == "arena_create_squad":
            self.next_code += 1
            sid = str(uuid.uuid4())
            code = f"ACDEF{self.next_code}"
            self.squads[sid] = {
                "id": sid, "name": body["squad_name"], "owner_id": actor,
                "invite_code": code, "ranking_stats": body["stats"],
                "created_at": "2026-12-23T10:00:00+00:00",
                "updated_at": "2026-12-23T10:00:00+00:00"}
            self.members[sid] = {actor: "owner"}
            return httpx.Response(200, json=self.squad_json(sid, actor))

        if name == "arena_join_squad":
            code = "".join(ch for ch in body["code"].upper() if ch.isalnum())
            sid = next((sid for sid, s in self.squads.items() if s["invite_code"] == code), None)
            if sid is None:
                return self.fail("P0002", "No squad has that invite code.")
            self.members[sid].setdefault(actor, "member")
            return httpx.Response(200, json=self.squad_json(sid, actor))

        if name == "arena_get_squad":
            sid = body["squad_id"]
            if sid not in self.squads:
                return self.fail("P0002", "No such squad.")
            if actor not in self.members[sid]:
                return self.fail("42501", "You are not in this squad.")
            return httpx.Response(200, json=self.squad_json(sid, actor))

        if name == "arena_update_squad":
            sid = body["squad_id"]
            s = self.squads.get(sid)
            if not s:
                return self.fail("P0002", "No such squad.")
            if s["owner_id"] != actor:
                return self.fail("42501", "Only the squad owner can change it.")
            if body.get("new_name") is not None:
                s["name"] = body["new_name"]
            if body.get("new_stats") is not None:
                s["ranking_stats"] = body["new_stats"]
            return httpx.Response(200, json=self.squad_json(sid, actor))

        if name == "arena_leave_squad":
            sid = body["squad_id"]
            if sid not in self.squads:
                return self.fail("P0002", "No such squad.")
            if actor not in self.members[sid]:
                return self.fail("42501", "You are not in this squad.")
            self.members[sid].pop(actor)
            self.plays = {k: v for k, v in self.plays.items() if k[1] != actor}
            self.notices = [n for n in self.notices if n["user_id"] != actor]
            self.messages = [m for m in self.messages
                             if not (m["squad_id"] == sid and m["user_id"] == actor)]
            if self.squads[sid]["owner_id"] == actor:
                if not self.members[sid]:
                    self.squads.pop(sid)
                    return httpx.Response(200, json={"left": True, "deleted": True})
                nxt = next(iter(self.members[sid]))
                self.members[sid][nxt] = "owner"
                self.squads[sid]["owner_id"] = nxt
                return httpx.Response(200, json={"left": True, "deleted": False,
                                                 "new_owner_id": nxt})
            return httpx.Response(200, json={"left": True, "deleted": False})

        if name == "arena_list_squad_messages":
            sid = body["squad_id"]
            if sid not in self.squads:
                return self.fail("P0002", "No such squad.")
            if actor not in self.members.get(sid, {}):
                return self.fail("42501", "You are not in this squad.")
            can_delete = (self.squads[sid]["owner_id"] == actor
                          or self.profiles[actor].get("role") == "admin")
            rows = [self.message_json(m, actor, can_delete)
                    for m in self.messages if m["squad_id"] == sid]
            return httpx.Response(200, json={"messages": rows, "squad_id": sid})

        if name == "arena_send_squad_message":
            sid = body["squad_id"]
            if sid not in self.squads:
                return self.fail("P0002", "No such squad.")
            if actor not in self.members.get(sid, {}):
                return self.fail("42501", "You are not in this squad.")
            text = (body.get("body") or "").strip()
            if not text:
                return self.fail("23514", "Type a message first.")
            if len(text) > 1000:
                return self.fail("23514", "Keep messages to 1000 characters.")
            msg = {"id": str(uuid.uuid4()), "squad_id": sid, "user_id": actor,
                   "body": text, "created_at": "now"}
            self.messages.append(msg)
            can_delete = (self.squads[sid]["owner_id"] == actor
                          or self.profiles[actor].get("role") == "admin")
            return httpx.Response(200, json={
                "message": self.message_json(msg, actor, can_delete)})

        if name == "arena_delete_squad_message":
            msg = next((m for m in self.messages if m["id"] == body["message_id"]), None)
            if msg is None:
                return self.fail("P0002", "No such message.")
            s = self.squads.get(msg["squad_id"])
            if not s:
                return self.fail("P0002", "No such squad.")
            if s["owner_id"] != actor and self.profiles[actor].get("role") != "admin":
                return self.fail("42501", "Only the squad owner can delete messages.")
            self.messages.remove(msg)
            return httpx.Response(200, json={"deleted": True, "id": msg["id"],
                                             "squad_id": msg["squad_id"]})

        if name == "arena_remove_squad_member":
            sid = body["squad_id"]
            if sid not in self.squads:
                return self.fail("P0002", "No such squad.")
            mid = body["member_id"]
            if actor not in self.members.get(sid, {}) and self.profiles[actor].get("role") != "admin":
                if self.squads[sid]["owner_id"] != actor:
                    return self.fail("42501", "Only the squad owner can remove members.")
            if mid not in self.members.get(sid, {}):
                return self.fail("P0002", "That person is not in this squad.")
            if self.squads[sid]["owner_id"] != actor and self.profiles[actor].get("role") != "admin":
                return self.fail("42501", "Only the squad owner can remove members.")
            if mid == self.squads[sid]["owner_id"]:
                return self.fail("23514", "The owner cannot be removed.")
            self.members[sid].pop(mid)
            self.plays = {k: v for k, v in self.plays.items() if k[1] != mid}
            self.notices = [n for n in self.notices if n["user_id"] != mid]
            self.messages = [m for m in self.messages
                             if not (m["squad_id"] == sid and m["user_id"] == mid)]
            return httpx.Response(200, json={"removed": True, "user_id": mid})

        if name == "arena_squad_board":
            if actor not in self.members.get(body["squad_id"], {}):
                return self.fail("42501", "You are not in this squad.")
            s = self.squads[body["squad_id"]]
            rows = [{"user_id": u, "display_name": self.name(u), "is_you": u == actor,
                     "rank": i + 1, "correct_answers": 12 - i,
                     "questions_answered": 20, "accuracy": 60.0,
                     "practice_time_ms": 5000, "average_answer_ms": 250.0,
                     "alarms_dismissed": 2, "active_days": 3}
                    for i, u in enumerate(self.members[body["squad_id"]])]
            return httpx.Response(200, json={
                "squad_id": body["squad_id"], "squad_name": s["name"],
                "period": body["period"], "timezone": "Africa/Nairobi",
                "ranking_stats": s["ranking_stats"], "min_answers": 10, "rows": rows})

        if name == "arena_propose_challenge":
            sid = body["squad_id"]
            if sid not in self.squads:
                return self.fail("P0002", "No such squad.")
            if actor not in self.members.get(sid, {}):
                return self.fail("42501", "You are not in this squad.")
            owner = self.squads[sid]["owner_id"] == actor
            cid = str(uuid.uuid4())
            challenge = {
                "id": cid, "squad_id": sid, "proposed_by": actor,
                "status": "open" if owner else "pending",
                "question_count": body["question_count"],
                "deadline": body["deadline"],
                "created_at": "2026-12-23T10:00:00+00:00",
                "decided_by": actor if owner else None, "decided_at": None,
                "topics": body["topics"],
                "questions": QUESTIONS[:body["question_count"]],
            }
            self.challenges[cid] = challenge
            return httpx.Response(200, json=self.challenge_json(challenge, actor))

        if name == "arena_decide_challenge":
            c = self.challenges.get(body["challenge_id"])
            if not c:
                return self.fail("P0002", "No such challenge.")
            if self.squads[c["squad_id"]]["owner_id"] != actor:
                return self.fail("42501", "Only the squad owner can approve or reject proposals.")
            if c["status"] != "pending":
                return self.fail("55000", "That proposal has already been decided.")
            c["status"] = "open" if body["approve"] else "rejected"
            c["decided_by"] = actor
            if body["approve"]:
                for u in self.members[c["squad_id"]]:
                    if u != actor:
                        self.notices.append({"id": str(uuid.uuid4()), "user_id": u,
                                             "squad_id": c["squad_id"], "challenge_id": c["id"],
                                             "kind": "challenge_posted", "created_at": "now",
                                             "read_at": None})
            return httpx.Response(200, json=self.challenge_json(c, actor))

        if name == "arena_list_challenges":
            sid = body["squad_id"]
            if actor not in self.members.get(sid, {}):
                return self.fail("42501", "You are not in this squad.")
            cs = [c for c in self.challenges.values() if c["squad_id"] == sid]
            owner = self.squads[sid]["owner_id"] == actor
            return httpx.Response(200, json={
                "squad_id": sid, "is_owner": owner,
                "open": [self.challenge_json(c, actor) for c in cs if c["status"] == "open"],
                "pending": [self.challenge_json(c, actor) for c in cs
                            if c["status"] == "pending"
                            and (owner or c["proposed_by"] == actor)]})

        if name == "arena_challenge_board":
            c = self.challenges.get(body["challenge_id"])
            if not c:
                return self.fail("P0002", "No such challenge.")
            if actor not in self.members.get(c["squad_id"], {}):
                return self.fail("42501", "You are not in this squad.")
            board = sorted(
                [{"user_id": u, "display_name": self.name(u), "is_you": u == actor,
                  "rank": 1, "status": p["status"], "score": p["score"],
                  "correct_count": p["correct_count"], "answered_count": p["answered_count"],
                  "question_count": c["question_count"], "total_time_ms": p["total_time_ms"],
                  "started_at": p["started_at"], "finished_at": p["finished_at"]}
                 for (cid, u), p in self.plays.items() if cid == c["id"]],
                key=lambda r: (-r["score"], r["user_id"]))
            return httpx.Response(200, json={"challenge": self.challenge_json(c, actor),
                                             "board": board})

        if name == "arena_start_challenge_play":
            c = self.challenges.get(body["challenge"])
            if not c:
                return self.fail("P0002", "No such challenge.")
            if actor not in self.members.get(c["squad_id"], {}):
                return self.fail("42501", "You are not in this squad.")
            if c["status"] != "open":
                return self.fail("23514", "This challenge is not open.")
            p = self.plays.setdefault((c["id"], actor), {
                "id": str(uuid.uuid4()), "status": "playing", "score": 0,
                "correct_count": 0, "answered_count": 0, "total_time_ms": 0,
                "opened_at": None, "started_at": "now", "finished_at": None})
            return httpx.Response(200, json={"challenge": self.challenge_json(c, actor),
                                             "play": {k: p[k] for k in (
                                                 "id", "status", "score", "correct_count",
                                                 "answered_count", "total_time_ms",
                                                 "started_at", "finished_at")}})

        if name == "arena_next_challenge_question":
            c = self.challenges.get(body["challenge"])
            if not c:
                return self.fail("P0002", "No such challenge.")
            p = self.plays.get((body["challenge"], actor))
            if not p:
                return self.fail("23514", "Start the challenge first.")
            if p["status"] != "playing":
                return httpx.Response(200, json={
                    "finished": True, "expired": p["status"] == "expired",
                    "question_count": c["question_count"], "play": {
                        "status": p["status"], "score": p["score"],
                        "correct_count": p["correct_count"],
                        "answered_count": p["answered_count"],
                        "total_time_ms": p["total_time_ms"]}})
            pos = p["answered_count"]
            q = c["questions"][pos]
            p["opened_at"] = p["opened_at"] or "now"
            return httpx.Response(200, json={
                "finished": False, "question_count": c["question_count"],
                "opened_at": p["opened_at"],
                "play": {"status": p["status"], "score": p["score"],
                         "correct_count": p["correct_count"],
                         "answered_count": p["answered_count"],
                         "total_time_ms": p["total_time_ms"]},
                "question": {"position": pos + 1, "id": q["id"], "type": q["type"],
                             "text": q["text"], "options": q["options"],
                             "image_path": ""}})

        if name == "arena_challenge_answer_key":
            c = self.challenges.get(body["challenge"])
            if not c:
                return self.fail("P0002", "No such challenge.")
            p = self.plays.get((body["challenge"], actor))
            if not p:
                return self.fail("23514", "Start the challenge first.")
            if body.get("client_answer_id"):
                saved = next((a for a in self.answers.get((body["challenge"], actor), [])
                              if a["client_answer_id"] == body["client_answer_id"]), None)
                if saved is not None:
                    q = next(q for q in c["questions"] if q["id"] == saved["question_id"])
                    return httpx.Response(200, json={
                        "question_id": q["id"], "type": q["type"], "answer": q["answer"],
                        "alt_answers": q["alt_answers"], "explanation": q["explanation"]})
            if p["status"] != "playing" or p["opened_at"] is None:
                return self.fail("23514", "Open the question before answering.")
            q = c["questions"][p["answered_count"]]
            return httpx.Response(200, json={
                "question_id": q["id"], "type": q["type"], "answer": q["answer"],
                "alt_answers": q["alt_answers"], "explanation": q["explanation"]})

        if name == "arena_answer_challenge_question":
            c = self.challenges.get(body["challenge"])
            if not c:
                return self.fail("P0002", "No such challenge.")
            p = self.plays.get((body["challenge"], actor))
            if not p:
                return self.fail("23514", "This play is not running.")
            saved = self.answers.setdefault((body["challenge"], actor), [])
            existing = next((a for a in saved
                             if a["client_answer_id"] == body["client_answer_id"]), None)
            if existing is None:
                if p["status"] != "playing":
                    return self.fail("23514", "This play is not running.")
                pos = p["answered_count"] + 1
                q = c["questions"][pos - 1]
                if body["question_id"] != q["id"]:
                    return self.fail("23514", "That is not the next question.")
                existing = {
                    "position": pos, "question_id": q["id"], "answer": body["answer"],
                    "client_answer_id": body["client_answer_id"],
                    "correct": body["correct"], "elapsed_ms": 1200,
                    "points": 1000 if body["correct"] else 0, "answered_at": "now",
                    "correct_answer": q["answer"], "alt_answers": q["alt_answers"],
                    "explanation": q["explanation"]}
                saved.append(existing)
                p["answered_count"] += 1
                p["score"] += existing["points"]
                p["correct_count"] += 1 if body["correct"] else 0
                p["total_time_ms"] += existing["elapsed_ms"]
                p["opened_at"] = None
                if p["answered_count"] >= c["question_count"]:
                    p["status"] = "finished"
                    p["finished_at"] = "now"
            return httpx.Response(200, json={
                "play": {k: p[k] for k in ("status", "score", "correct_count",
                                           "answered_count", "total_time_ms")},
                "question_count": c["question_count"],
                "finished": p["status"] == "finished",
                "answer": existing})

        if name == "arena_create_room":
            if self.profiles[actor]["plan"] != "premium":
                return self.fail("42501", "Live rooms need a paid plan.")
            rname = (body.get("room_name") or "").strip()
            if not 1 <= len(rname) <= 60:
                return self.fail("23514", "Give your room a name of 1 to 60 characters.")
            if not body.get("topics") and not body.get("units"):
                return self.fail("23514", "Choose at least one topic.")
            qc = body.get("question_count") or 0
            if qc < 1 or qc > 20:
                return self.fail("23514", "Choose between 1 and 20 questions.")
            if not 5 <= (body.get("seconds_per_question") or 0) <= 120:
                return self.fail("23514", "Choose 5 to 120 seconds per question.")
            if body.get("reveal_mode") not in ("each", "end"):
                return self.fail("23514", "Choose to reveal each answer or at the end.")
            self.next_room_code += 1
            alphabet = "ACDEFHJKMNPRTUVWXY"
            n = self.next_room_code
            code = "".join(alphabet[(n * 5 + i * 7) % len(alphabet)] for i in range(6))
            rid = str(uuid.uuid4())
            questions = [dict(q) for q in (QUESTIONS * 4)[:qc]]
            now = self._now()
            self.rooms[rid] = {
                "id": rid, "code": code, "name": rname,
                "host_id": actor, "status": "lobby",
                "attempt": 1,
                "question_count": qc,
                "seconds_per_question": body["seconds_per_question"],
                "reveal_mode": body["reveal_mode"],
                "uses_premium": "arena-tp" in (body.get("topics") or []),
                "topics": list(body.get("topics") or []),
                "units": list(body.get("units") or []),
                "current_index": 0, "started_at": None, "finished_at": None,
                "starts_at": None, "question_started_at": None,
                "question_deadline": None,
                "created_at": self._iso(now),
                "expires_at": self._iso(now + timedelta(minutes=30)),
                "questions": questions,
                "members": {actor: {"left_at": None, "score": 0,
                                    "correct_count": 0, "answered_count": 0,
                                    "total_time_ms": 0}},
            }
            return httpx.Response(200, json=self.room_state(rid, actor))

        if name == "arena_list_rooms":
            rows = []
            for rid, r in self.rooms.items():
                m = r["members"].get(actor)
                if m and m["left_at"] is None:
                    rows.append({"id": rid, "code": r["code"],
                                 "name": r.get("name", "Arena room"),
                                 "share_url": f"https://brainoclock.onrender.com/join.html?room={r['code']}",
                                 "host_id": r["host_id"],
                                 "host_name": self.name(r["host_id"]),
                                 "status": r["status"],
                                 "question_count": r["question_count"],
                                 "seconds_per_question": r["seconds_per_question"],
                                 "reveal_mode": r["reveal_mode"],
                                 "uses_premium": r["uses_premium"],
                                 "current_index": r["current_index"],
                                 "is_host": r["host_id"] == actor,
                                 "is_member": True,
                                 "player_count": sum(
                                     1 for x in r["members"].values()
                                     if x["left_at"] is None),
                                 "your_score": m["score"],
                                 "your_answered": m["answered_count"]})
            return httpx.Response(200, json={"rooms": rows})

        if name == "arena_join_room":
            code = "".join(ch for ch in str(body.get("code", "")).upper()
                           if ch.isalnum())
            room = next((r for r in self.rooms.values() if r["code"] == code), None)
            if room is None:
                return self.fail("P0002", "No room has that code.")
            mine = room["members"].get(actor)
            if mine and mine["left_at"] is None:
                return httpx.Response(200, json=self.room_state(room["id"], actor))
            if mine:
                if room["status"] != "lobby":
                    return self.fail("23514", "You already left this game.")
                mine["left_at"] = None
            else:
                if room["status"] == "playing":
                    return self.fail("23514", "This game has already started.")
                if room["status"] != "lobby":
                    return self.fail("23514", "This room has ended.")
                room["members"][actor] = {
                    "left_at": None, "score": 0, "correct_count": 0,
                    "answered_count": 0, "total_time_ms": 0}
            return httpx.Response(200, json=self.room_state(room["id"], actor))

        if name == "arena_get_room":
            rid = body["room"]
            room = self.rooms.get(rid)
            if room is None:
                return self.fail("P0002", "No such room.")
            mine = room["members"].get(actor)
            if not mine or mine["left_at"] is not None:
                return self.fail("42501", "You are not in this room.")
            return httpx.Response(200, json=self.room_state(rid, actor))

        if name == "arena_start_room":
            rid = body["room"]
            room = self.rooms.get(rid)
            if room is None:
                return self.fail("P0002", "No such room.")
            mine = room["members"].get(actor)
            if not mine or mine["left_at"] is not None:
                return self.fail("42501", "You are not in this room.")
            if room["host_id"] != actor:
                return self.fail("42501", "Only the host can start the room.")
            if room["status"] == "playing":
                return self.fail("55000", "This game has already started.")
            if room["status"] != "lobby":
                return self.fail("23514", "This room has ended.")
            active = sum(1 for x in room["members"].values() if x["left_at"] is None)
            if active < 2:
                return self.fail("23514", "At least 2 players are needed to start.")
            now = self._now()
            room["status"] = "playing"
            room["current_index"] = 0
            room["started_at"] = self._iso(now)
            room["starts_at"] = self._iso(now + timedelta(seconds=5))
            room["question_started_at"] = None
            room["question_deadline"] = None
            room["finished_at"] = None
            room["expires_at"] = self._iso(
                now + timedelta(seconds=5 + room["question_count"] *
                                      (room["seconds_per_question"] + 6)))
            return httpx.Response(200, json=self.room_state(rid, actor))

        if name == "arena_update_room":
            room = self.rooms.get(body["room"])
            if room is None:
                return self.fail("P0002", "No such room.")
            if actor not in self.profiles:
                return self.fail("P0002", "No such account.")
            if room["host_id"] != actor:
                return self.fail("42501", "Only the host can edit this room.")
            if room["status"] != "lobby":
                return self.fail("23514", "Room settings can only be changed in the lobby.")
            if self.profiles[actor]["plan"] != "premium":
                return self.fail("42501", "Live rooms need a paid plan.")
            new_name = body.get("new_name")
            if new_name is not None:
                clean_name = new_name.strip()
                if not 1 <= len(clean_name) <= 60:
                    return self.fail("23514", "Give your room a name of 1 to 60 characters.")
            else:
                clean_name = None
            qc = body.get("question_count") or 0
            if qc < 1 or qc > 20:
                return self.fail("23514", "Choose between 1 and 20 questions.")
            secs = body.get("seconds_per_question") or 0
            if not 5 <= secs <= 120:
                return self.fail("23514", "Choose 5 to 120 seconds per question.")
            if body.get("reveal_mode") not in ("each", "end"):
                return self.fail("23514", "Choose to reveal each answer or at the end.")
            topics = [t.strip() for t in (body.get("topics") or []) if t.strip()]
            units = [u.strip() for u in (body.get("units") or []) if u.strip()]
            if not topics and not units:
                return self.fail("23514", "Choose at least one topic.")
            allowed_topics = {"arena-tg", "arena-tp"}
            allowed_units = {"lr-unit"}
            if any(t not in allowed_topics for t in topics) or any(
                    u not in allowed_units for u in units):
                return self.fail("23514", "One of the chosen topics is not available.")
            if new_name is not None:
                room["name"] = clean_name
            room.update(
                question_count=qc, seconds_per_question=secs,
                reveal_mode=body["reveal_mode"], topics=topics, units=units,
                uses_premium="arena-tp" in topics,
                questions=[dict(q) for q in (QUESTIONS * 4)[:qc]])
            return httpx.Response(200, json=self.room_state(room["id"], actor))

        if name == "arena_room_question":
            rid = body["room"]
            room = self.rooms.get(rid)
            if room is None:
                return self.fail("P0002", "No such room.")
            mine = room["members"].get(actor)
            if not mine or mine["left_at"] is not None:
                return self.fail("42501", "You are not in this room.")
            state = self.room_state(rid, actor)
            return httpx.Response(200, json={
                "status": room["status"],
                "finished": room["status"] in ("finished", "cancelled", "expired"),
                "started": room["status"] == "playing",
                "question_count": room["question_count"],
                "position": room["current_index"],
                "answered": state["you"]["answered_current"],
                "question_started_at": room.get("question_started_at"),
                "deadline": room.get("question_deadline"), "server_time": "now",
                "question": state["question"],
            })

        if name == "arena_room_answer_key":
            rid = body["room"]
            room = self.rooms.get(rid)
            if room is None:
                return self.fail("P0002", "No such room.")
            mine = room["members"].get(actor)
            if not mine or mine["left_at"] is not None:
                return self.fail("42501", "You are not in this room.")
            cid = body.get("client_answer_id")
            saved = next((a for a in self.room_answers.get((rid, actor), [])
                          if a["client_answer_id"] == cid), None)
            if saved is not None:
                return httpx.Response(200, json=self.room_key(rid, saved["position"]))
            self._sync_room(room)
            if room["status"] != "playing":
                return self.fail("23514", "This game is not running.")
            if room["current_index"] < 1:
                return self.fail("23514", "That question is unavailable.")
            if any(a["position"] == room["current_index"]
                   for a in self.room_answers.get((rid, actor), [])):
                return self.fail("23514", "You have already answered that question.")
            return httpx.Response(200, json=self.room_key(rid, room["current_index"]))

        if name == "arena_answer_room_question":
            rid = body["room"]
            room = self.rooms.get(rid)
            if room is None:
                return self.fail("P0002", "No such room.")
            mine = room["members"].get(actor)
            if not mine or mine["left_at"] is not None:
                return self.fail("42501", "You are not in this room.")
            saved = next((a for a in self.room_answers.get((rid, actor), [])
                          if a["client_answer_id"] == body["client_answer_id"]), None)
            if saved is None:
                self._sync_room(room)
                if room["status"] != "playing":
                    return self.fail("23514", "This game is not running.")
                if room["current_index"] < 1:
                    return self.fail("23514", "That is not the live question.")
                q = room["questions"][room["current_index"] - 1]
                if q["id"] != body["question_id"]:
                    return self.fail("23514", "That is not the live question.")
                deadline = self._parse(room.get("question_deadline"))
                if deadline is not None and self._now() > deadline + timedelta(seconds=1):
                    return self.fail("23514", "Time is up for that question.")
                correct = bool(body["correct"])
                saved = {
                    "position": room["current_index"], "question_id": q["id"],
                    "client_answer_id": body["client_answer_id"],
                    "answer": body["answer"], "correct": correct,
                    "elapsed_ms": 1000,
                    "points": 1000 + 417 if correct else 0,
                    "answered_at": self._iso(self._now()),
                }
                self.room_answers.setdefault((rid, actor), []).append(saved)
                mine["score"] += saved["points"]
                mine["correct_count"] += 1 if correct else 0
                mine["answered_count"] += 1
                mine["total_time_ms"] += saved["elapsed_ms"] if correct else 0
                self._sync_room(room)
            return httpx.Response(200, json=self.answer_result(rid, actor, saved))

        if name == "arena_leave_room":
            rid = body["room"]
            room = self.rooms.get(rid)
            if room is None:
                return self.fail("P0002", "No such room.")
            mine = room["members"].get(actor)
            if not mine or mine["left_at"] is not None:
                return self.fail("42501", "You are not in this room.")
            ended = False
            if room["host_id"] == actor and room["status"] in ("lobby", "playing"):
                room["status"] = "cancelled"
                room["finished_at"] = self._iso()
                ended = True
            mine["left_at"] = self._iso()
            return httpx.Response(200, json={
                "left": True, "room_ended": ended, "status": room["status"]})

        if name == "arena_rematch_room":
            rid = body["room"]
            room = self.rooms.get(rid)
            if room is None:
                return self.fail("P0002", "No such room.")
            if room["host_id"] != actor:
                return self.fail("42501", "Only the host can start a rematch.")
            if room["status"] != "finished":
                return self.fail("23514", "Finish the game before starting a rematch.")
            if self.profiles[actor]["plan"] != "premium":
                return self.fail("42501", "Live rooms need a paid plan.")
            active = sum(1 for x in room["members"].values() if x["left_at"] is None)
            if active < 2:
                return self.fail("23514", "At least 2 players are needed to start.")
            qc = body.get("question_count") or 0
            if not 1 <= qc <= 20:
                return self.fail("23514", "Choose between 1 and 20 questions.")
            if not 5 <= (body.get("seconds_per_question") or 0) <= 120:
                return self.fail("23514", "Choose 5 to 120 seconds per question.")
            if body.get("reveal_mode") not in ("each", "end"):
                return self.fail("23514", "Choose to reveal each answer or at the end.")
            if not body.get("topics") and not body.get("units"):
                return self.fail("23514", "Choose at least one topic.")
            if not any(t in ("arena-tg", "arena-tp", "lr-guest", "lr-unit")
                       for t in (body.get("topics") or []) + (body.get("units") or [])):
                return self.fail("23514", "One of the chosen topics is not available.")
            # Keep the finished attempt before wiping the live room's data.
            self.archive_room(room)
            for key in list(self.room_answers):
                if key[0] == rid:
                    self.room_answers.pop(key, None)
            for m in room["members"].values():
                m.update(score=0, correct_count=0, answered_count=0, total_time_ms=0)
            now = self._now()
            qc_secs = body["seconds_per_question"]
            room["questions"] = [dict(q) for q in (QUESTIONS * 4)[:qc]]
            room.update(
                question_count=qc,
                seconds_per_question=qc_secs,
                reveal_mode=body["reveal_mode"],
                uses_premium="arena-tp" in (body.get("topics") or []),
                topics=list(body.get("topics") or []),
                units=list(body.get("units") or []),
                attempt=room.get("attempt", 1) + 1,
                status="playing", current_index=0,
                started_at=self._iso(now),
                starts_at=self._iso(now + timedelta(seconds=5)),
                question_started_at=None, question_deadline=None,
                finished_at=None,
                expires_at=self._iso(
                    now + timedelta(seconds=5 + qc * (qc_secs + 6))))
            return httpx.Response(200, json=self.room_state(rid, actor))

        if name == "arena_room_review":
            rid = body["room"]
            attempt_id = body.get("attempt")
            archived = None
            if rid not in self.rooms:
                archived = next((a for attempts in self.room_attempts.values()
                                 for a in attempts if a["id"] == rid), None)
                if archived is None:
                    return self.fail("P0002", "No such room.")
                rid = archived["room_id"]
                if attempt_id is None:
                    attempt_id = archived["id"]
                elif attempt_id != archived["id"]:
                    return self.fail("P0002", "That room attempt is not available.")
            if attempt_id is not None:
                archived = next((a for a in self.room_attempts.get(rid, [])
                                 if a["id"] == attempt_id), None)
                if archived is None:
                    return self.fail("P0002", "That room attempt is not available.")
                if actor not in archived["members"]:
                    return self.fail("42501", "You are not in this room.")
                return httpx.Response(200, json=self.attempt_review(archived, actor))
            room = self.rooms.get(rid)
            if room is None:
                return self.fail("P0002", "No such room.")
            if actor not in room["members"]:
                return self.fail("42501", "You are not in this room.")
            if room["status"] not in ("finished", "cancelled", "expired"):
                return self.fail("23514", "Finish the game before reviewing it.")
            state = self.room_state(rid, actor)
            answers = self.room_answers.get((rid, actor), [])
            state["questions"] = []
            for idx, q in enumerate(room["questions"], 1):
                a = next((x for x in answers if x["position"] == idx), None)
                state["questions"].append({
                    "position": idx, "id": q["id"], "type": q["type"],
                    "text": q["text"], "options": q["options"], "image_path": "",
                    "correct_answer": q["answer"], "alt_answers": q["alt_answers"],
                    "explanation": q["explanation"],
                    "your_answer": None if a is None else {
                        "answer": a["answer"], "correct": a["correct"],
                        "elapsed_ms": a["elapsed_ms"], "points": a["points"],
                        "answered_at": a["answered_at"]}})
            return httpx.Response(200, json=state)

        if name == "arena_challenge_review":
            cid = body["challenge"]
            c = self.challenges.get(cid)
            if c is None:
                return self.fail("P0002", "No such challenge.")
            if actor not in self.members.get(c["squad_id"], {}):
                return self.fail("42501", "You are not in this squad.")
            p = self.plays.get((cid, actor))
            if p is None:
                return self.fail("P0002", "You have not played this challenge.")
            if p["status"] not in ("finished", "expired"):
                return self.fail("23514", "Finish the challenge before reviewing it.")
            answers = self.answers.get((cid, actor), [])
            questions = []
            for idx, q in enumerate(c["questions"], 1):
                a = next((x for x in answers if x["position"] == idx), None)
                questions.append({
                    "position": idx, "id": q["id"], "type": q["type"],
                    "text": q["text"], "options": q["options"], "image_path": "",
                    "correct_answer": q["answer"], "alt_answers": q["alt_answers"],
                    "explanation": q["explanation"],
                    "your_answer": None if a is None else {
                        "answer": a["answer"], "correct": a["correct"],
                        "elapsed_ms": a["elapsed_ms"], "points": a["points"],
                        "answered_at": a["answered_at"]}})
            return httpx.Response(200, json={
                "challenge": self.challenge_json(c, actor),
                "play": {k: p[k] for k in (
                    "id", "status", "score", "correct_count", "answered_count",
                    "total_time_ms", "started_at", "finished_at")},
                "questions": questions})

        if name == "arena_list_notices":
            return httpx.Response(200, json={
                "unread": sum(1 for n in self.notices if n["user_id"] == actor and not n["read_at"]),
                "notices": [n for n in self.notices if n["user_id"] == actor]})

        if name == "arena_read_notices":
            ids = body.get("notice_ids")
            marked = 0
            for n in self.notices:
                if n["user_id"] == actor and n["read_at"] is None and (ids is None or n["id"] in ids):
                    n["read_at"] = "now"
                    marked += 1
            return httpx.Response(200, json={"marked": marked,
                                             "unread": sum(1 for n in self.notices
                                                           if n["user_id"] == actor and not n["read_at"])})

        if name == "arena_block_user":
            if body["target"] == actor:
                return self.fail("23514", "You cannot block yourself.")
            self.blocks.add((actor, body["target"]))
            return httpx.Response(200, json={"blocked": True, "user_id": body["target"]})

        if name == "arena_unblock_user":
            self.blocks.discard((actor, body["target"]))
            return httpx.Response(200, json={"blocked": False, "user_id": body["target"]})

        if name == "arena_list_blocks":
            return httpx.Response(200, json={"blocks": [
                {"user_id": t, "display_name": self.name(t), "created_at": "now"}
                for b, t in self.blocks if b == actor]})

        if name == "arena_report_user":
            if not body.get("source_id"):
                return self.fail("23514", "Choose what you are reporting.")
            self.reports.append(body)
            return httpx.Response(200, json={"id": "r1", "status": "open"})

        return super().supabase_from_rpc(name, body)

    def supabase_from_rpc(self, name: str, body: dict) -> httpx.Response:
        return httpx.Response(200, json={})

    def supabase(self, request: httpx.Request, path: str) -> httpx.Response:
        if path == "/realtime/v1/api/broadcast":
            assert request.headers["apikey"] == "secret-key"
            assert request.headers["authorization"] == "Bearer secret-key"
            assert request.headers["content-type"] == "application/json"
            self.broadcast_headers.append(dict(request.headers))
            if self.broadcast_status == -1:
                raise httpx.ConnectError("broadcast down")
            if self.broadcast_status >= 400:
                return httpx.Response(self.broadcast_status, json={"message": "down"})
            messages = json.loads(request.content)["messages"]
            self.broadcasts.extend(messages)
            return httpx.Response(200, json={"ok": True})
        if path.startswith("/rest/v1/rpc/"):
            name = path.removeprefix("/rest/v1/rpc/")
            body = json.loads(request.content) if request.content else {}
            return self.rpc(name, body)
        return super().supabase(request, path)


@pytest.fixture
def arena():
    return ArenaWorld()


@pytest.fixture
def client(arena):
    http = httpx.AsyncClient(transport=httpx.MockTransport(arena.handle))
    with TestClient(create_app(SETTINGS, http)) as test_client:
        yield test_client


def future(hours: int = 24) -> str:
    return (datetime.now(timezone.utc) + timedelta(hours=hours)).isoformat()


# --------------------------------------------------------------- status
def test_status_and_limits(client):
    free = client.get("/v1/arena/status", headers=auth("good")).json()
    assert free["can_host"] is False and free["premium_questions"] is False
    assert free["room_max_players"] == 10 and free["timezone"] == "Africa/Nairobi"
    paid = client.get("/v1/arena/status", headers=auth("rich")).json()
    assert paid["can_host"] is True and paid["premium_questions"] is True
    assert client.get("/v1/arena/status").status_code == 401


# ---------------------------------------------------------------- squads
def test_squad_create_join_update_board_and_handover(client, arena):
    created = client.post("/v1/arena/squads", headers=auth("good"),
                          json={"name": "  Night Owls  ", "ranking_stats": ["correct_answers"]})
    assert created.status_code == 200, created.text
    squad = created.json()["squad"]
    assert squad["name"] == "Night Owls" and squad["is_owner"] is True
    assert squad["invite_code"].startswith("ACDEF")
    assert "email" not in created.text and "plan" not in created.text
    sid = squad["id"]

    joined = client.post("/v1/arena/squads/join", headers=auth("rich"),
                         json={"code": squad["invite_code"].lower()})
    assert joined.status_code == 200
    assert joined.json()["squad"]["your_role"] == "member"
    assert len(joined.json()["members"]) == 2
    assert client.get("/v1/arena/squads", headers=auth("good")).json()["squads"][0]["member_count"] == 2

    denied = client.post(f"/v1/arena/squads/{sid}/update", headers=auth("rich"),
                         json={"name": "Mine"})
    assert denied.status_code == 403 and denied.json()["detail"] == "Only the squad owner can change it."
    # FastAPI returns the verbatim database message; see route helper note below.
    changed = client.post(f"/v1/arena/squads/{sid}/update", headers=auth("good"),
                          json={"name": "Early Birds", "ranking_stats": ["accuracy", "active_days"]})
    assert changed.status_code == 200
    assert changed.json()["squad"]["name"] == "Early Birds"
    assert changed.json()["squad"]["ranking_stats"] == ["accuracy", "active_days"]

    board = client.get(f"/v1/arena/squads/{sid}/board?period=month", headers=auth("rich")).json()
    assert board["period"] == "month" and board["rows"][0]["display_name"] in ("Ama", "Bora")
    assert any(row["is_you"] for row in board["rows"])

    left = client.post(f"/v1/arena/squads/{sid}/leave", headers=auth("good")).json()
    assert left["left"] is True and left["new_owner_id"] == U2
    detail = client.get(f"/v1/arena/squads/{sid}", headers=auth("rich")).json()
    assert detail["squad"]["is_owner"] is True and detail["squad"]["your_role"] == "owner"

    last = client.post(f"/v1/arena/squads/{sid}/leave", headers=auth("rich")).json()
    assert last == {"left": True, "deleted": True}
    assert client.get(f"/v1/arena/squads/{sid}", headers=auth("rich")).status_code == 404


def test_squad_input_validation(client):
    assert client.post("/v1/arena/squads", headers=auth("good"), json={"name": ""}).status_code == 422
    assert client.post("/v1/arena/squads", headers=auth("good"),
                       json={"name": "S", "ranking_stats": []}).status_code == 422
    assert client.post("/v1/arena/squads/join", headers=auth("good"),
                       json={"code": "123"}).status_code == 422


# ------------------------------------------------------------ challenges
def test_member_proposes_owner_approves_and_notice_is_shown(client, arena):
    sid = client.post("/v1/arena/squads", headers=auth("good"),
                      json={"name": "Study"}).json()["squad"]["id"]
    client.post("/v1/arena/squads/join", headers=auth("rich"),
                json={"code": arena.squads[sid]["invite_code"]})

    proposed = client.post(f"/v1/arena/squads/{sid}/challenges", headers=auth("rich"),
                           json={"topics": ["arena-tg"], "question_count": 2,
                                 "deadline": future()})
    assert proposed.status_code == 200, proposed.text
    cid = proposed.json()["id"]
    assert proposed.json()["status"] == "pending"
    assert "answer" not in proposed.text and "Adrenaline" not in proposed.text

    listing = client.get(f"/v1/arena/squads/{sid}/challenges", headers=auth("good")).json()
    assert [c["id"] for c in listing["pending"]] == [cid]
    member_view = client.get(f"/v1/arena/squads/{sid}/challenges", headers=auth("rich")).json()
    assert [c["id"] for c in member_view["pending"]] == [cid]
    assert client.get(f"/v1/arena/squads/{sid}/challenges",
                      headers=auth("other")).status_code == 403
    assert client.post(f"/v1/arena/challenges/{cid}/decide", headers=auth("rich"),
                       json={"approve": True}).status_code == 403

    approved = client.post(f"/v1/arena/challenges/{cid}/decide", headers=auth("good"),
                           json={"approve": True})
    assert approved.status_code == 200 and approved.json()["status"] == "open"

    notices = client.get("/v1/arena/notices", headers=auth("rich")).json()
    assert notices["unread"] == 1 and notices["notices"][0]["kind"] == "challenge_posted"
    read = client.post("/v1/arena/notices/read", headers=auth("rich"), json={}).json()
    assert read == {"marked": 1, "unread": 0}


def test_proposal_validation_and_missing_squad(client):
    missing = "00000000-0000-0000-0000-000000000099"
    assert client.post(f"/v1/arena/squads/{missing}/challenges", headers=auth("good"),
                       json={"topics": ["t"], "question_count": 2,
                             "deadline": future()}).status_code == 404
    naive = (datetime.now() + timedelta(days=1)).replace(tzinfo=None).isoformat()
    assert client.post(f"/v1/arena/squads/{missing}/challenges", headers=auth("good"),
                       json={"topics": ["t"], "question_count": 2,
                             "deadline": naive}).status_code == 422
    assert client.post(f"/v1/arena/squads/{missing}/challenges", headers=auth("good"),
                       json={"topics": [], "question_count": 2,
                             "deadline": future()}).status_code == 422


def test_play_hands_out_one_question_at_a_time_and_hides_keys(client, arena):
    sid = client.post("/v1/arena/squads", headers=auth("good"),
                      json={"name": "Players"}).json()["squad"]["id"]
    cid = client.post(f"/v1/arena/squads/{sid}/challenges", headers=auth("good"),
                      json={"topics": ["arena-tg"], "question_count": 2,
                            "deadline": future()}).json()["id"]

    start = client.post(f"/v1/arena/challenges/{cid}/start", headers=auth("good")).json()
    assert start["play"]["status"] == "playing"
    first = client.get(f"/v1/arena/challenges/{cid}/question", headers=auth("good"))
    assert first.status_code == 200
    body = first.json()
    assert body["question"]["id"] == "q-saq" and body["question"]["position"] == 1
    assert "answer" not in body["question"] and "explanation" not in body["question"]
    assert "Adrenaline" not in first.text and "Epinephrine" not in first.text
    # Reopening returns the same question, not the next one.
    again = client.get(f"/v1/arena/challenges/{cid}/question", headers=auth("good")).json()
    assert again["question"]["id"] == "q-saq"

    wrong = client.post(f"/v1/arena/challenges/{cid}/answer", headers=auth("good"), json={
        "question_id": "q-saq", "answer": "Aspirin", "client_answer_id": str(uuid.uuid4())})
    assert wrong.status_code == 200, wrong.text
    assert wrong.json()["answer"]["correct"] is False
    assert wrong.json()["answer"]["points"] == 0
    assert wrong.json()["answer"]["correct_answer"] == "Adrenaline"
    assert wrong.json()["finished"] is False

    second = client.get(f"/v1/arena/challenges/{cid}/question", headers=auth("good")).json()
    assert second["question"]["id"] == "q-mcq" and second["question"]["position"] == 2
    assert "Atenolol" in second["question"]["options"]
    client_id = str(uuid.uuid4())
    payload = {"question_id": "q-mcq", "answer": "atenolol", "client_answer_id": client_id}
    right = client.post(f"/v1/arena/challenges/{cid}/answer", headers=auth("good"), json=payload)
    assert right.status_code == 200
    assert right.json()["answer"]["correct"] is True
    assert right.json()["answer"]["points"] == 1000
    assert right.json()["finished"] is True
    assert right.json()["play"]["score"] == 1000 and right.json()["play"]["status"] == "finished"
    # Retrying with the same id is idempotent and does not double-score.
    retry = client.post(f"/v1/arena/challenges/{cid}/answer", headers=auth("good"), json=payload)
    assert retry.status_code == 200 and retry.json()["play"]["score"] == 1000
    assert retry.json()["play"]["answered_count"] == 2

    board = client.get(f"/v1/arena/challenges/{cid}", headers=auth("good")).json()
    assert board["board"][0]["is_you"] is True and board["board"][0]["score"] == 1000


def test_answer_refuses_a_stale_question_id(client, arena):
    sid = client.post("/v1/arena/squads", headers=auth("good"),
                      json={"name": "Stale"}).json()["squad"]["id"]
    cid = client.post(f"/v1/arena/squads/{sid}/challenges", headers=auth("good"),
                      json={"topics": ["arena-tg"], "question_count": 1,
                            "deadline": future()}).json()["id"]
    client.post(f"/v1/arena/challenges/{cid}/start", headers=auth("good"))
    client.get(f"/v1/arena/challenges/{cid}/question", headers=auth("good"))
    stale = client.post(f"/v1/arena/challenges/{cid}/answer", headers=auth("good"), json={
        "question_id": "not-the-open-one", "answer": "x", "client_answer_id": str(uuid.uuid4())})
    assert stale.status_code == 409 and "next question" in stale.json()["detail"]


# --------------------------------------------------------------- moderation
def test_blocks_and_reports_use_display_names_only(client, arena):
    sid = client.post("/v1/arena/squads", headers=auth("good"),
                      json={"name": "Kind"}).json()["squad"]["id"]
    client.post("/v1/arena/squads/join", headers=auth("rich"),
                json={"code": arena.squads[sid]["invite_code"]})
    blocked = client.post("/v1/arena/blocks", headers=auth("good"),
                          json={"user_id": U2}).json()
    assert blocked == {"blocked": True, "user_id": U2}
    listed = client.get("/v1/arena/blocks", headers=auth("good")).json()
    assert listed["blocks"][0]["display_name"] == "Bora" and "email" not in listed
    client.post("/v1/arena/blocks/remove", headers=auth("good"), json={"user_id": U2})
    assert client.get("/v1/arena/blocks", headers=auth("good")).json()["blocks"] == []

    report = client.post("/v1/arena/reports", headers=auth("good"), json={
        "source": "squad", "source_id": sid, "user_id": U2,
        "reason": "spam", "note": "  posting lots  "})
    assert report.status_code == 200 and report.json()["status"] == "open"
    assert arena.reports[0]["reported"] == U2 and arena.reports[0]["note"] == "posting lots"
    assert client.post("/v1/arena/reports", headers=auth("good"), json={
        "source": "email", "source_id": sid, "user_id": U2, "reason": "spam"}).status_code == 422


# ------------------------------------------------------------------ grading
def test_server_marking_matches_short_answers_and_mcqs():
    assert grade_answer("adrenaline", "Adrenaline", ["Epinephrine"])
    assert grade_answer("epinephrine", "Adrenaline", ["Epinephrine"])
    assert grade_answer("adrenelin", "Adrenaline", [], "saq")       # one small typo
    assert not grade_answer("atropine", "Adrenaline", ["Epinephrine"])
    assert not grade_answer("not adrenaline", "Adrenaline", [], "saq")
    assert grade_answer("n acetyl cysteine", "N-acetylcysteine (NAC)", [], "saq")
    assert grade_answer("NAC", "N-acetylcysteine (NAC)", [], "saq")
    assert grade_answer("sodium and water", "sodium + water", [], "saq")
    assert not grade_answer("sodium", "sodium + water", [], "saq")
    assert grade_answer("atenolol", "Atenolol", [], "mcq")
    assert not grade_answer("Atenolol or atropine", "Atenolol", [], "mcq")
    assert not grade_answer("hypo", "hyper", [], "saq")
    assert not grade_answer("", "Adrenaline")
    # A typo that turns a word into a confusable opposite is refused.
    assert not grade_answer("hypotension", "hypertension", [], "saq")

# ------------------------------------------------------------- live rooms
def test_live_room_create_join_start_answer_and_leave(client, arena):
    denied = client.post("/v1/arena/rooms", headers=auth("good"), json={
        "name": "Test room",
        "topics": ["arena-tg"], "question_count": 2,
        "seconds_per_question": 30, "reveal_mode": "each"})
    assert denied.status_code == 403 and "paid plan" in denied.json()["detail"]

    created = client.post("/v1/arena/rooms", headers=auth("rich"), json={
        "name": "Test room",
        "topics": ["arena-tg"], "question_count": 2,
        "seconds_per_question": 30, "reveal_mode": "each"})
    assert created.status_code == 200, created.text
    state = created.json()
    room = state["room"]
    rid, code = room["id"], room["code"]
    assert room["status"] == "lobby" and room["is_host"] is True
    assert len(code) == 6 and code.isupper()
    assert state["question"] is None and state["results"] == []
    assert "email" not in created.text and "plan" not in created.text
    assert "Adrenaline" not in created.text

    listed = client.get("/v1/arena/rooms", headers=auth("rich")).json()
    assert listed["rooms"][0]["id"] == rid and listed["rooms"][0]["is_host"] is True
    assert "Adrenaline" not in json.dumps(listed)

    joined = client.post("/v1/arena/rooms/join", headers=auth("good"),
                         json={"code": code.lower()})
    assert joined.status_code == 200
    assert len(joined.json()["players"]) == 2
    assert "email" not in joined.text and "plan" not in joined.text
    assert joined.json()["question"] is None

    assert client.post(f"/v1/arena/rooms/{rid}/start", headers=auth("good")).status_code == 403
    started = client.post(f"/v1/arena/rooms/{rid}/start", headers=auth("rich"))
    assert started.status_code == 200 and started.json()["room"]["status"] == "playing"
    # The room first shows a get-ready countdown with no question loaded.
    countdown = started.json()
    assert countdown["room"]["current_index"] == 0
    assert countdown["room"]["starts_at"] is not None
    assert countdown["question"] is None and countdown["your_answer"] is None
    too_early = client.post(f"/v1/arena/rooms/{rid}/answer", headers=auth("good"), json={
        "question_id": "q-saq", "answer": "Adrenaline",
        "client_answer_id": str(uuid.uuid4())})
    assert too_early.status_code == 400
    early = client.get(f"/v1/arena/rooms/{rid}", headers=auth("good")).json()
    assert early["room"]["current_index"] == 0 and early["question"] is None
    arena.advance(5)

    guest_state = client.get(f"/v1/arena/rooms/{rid}", headers=auth("good"))
    assert guest_state.status_code == 200
    body = guest_state.json()
    assert body["room"]["current_index"] == 1
    assert body["question"]["id"] == "q-saq" and body["question"]["position"] == 1
    assert "answer" not in body["question"] and "Adrenaline" not in guest_state.text
    asked = client.get(f"/v1/arena/rooms/{rid}/question", headers=auth("good"))
    assert asked.status_code == 200 and asked.json()["question"]["id"] == "q-saq"
    assert "Adrenaline" not in asked.text

    stale = client.post(f"/v1/arena/rooms/{rid}/answer", headers=auth("good"), json={
        "question_id": "q-mcq", "answer": "Atenolol",
        "client_answer_id": str(uuid.uuid4())})
    assert stale.status_code == 409 and "live question" in stale.json()["detail"]

    client_id = str(uuid.uuid4())
    answer = client.post(f"/v1/arena/rooms/{rid}/answer", headers=auth("good"), json={
        "question_id": "q-saq", "answer": "adrenaline",
        "client_answer_id": client_id})
    assert answer.status_code == 200, answer.text
    data = answer.json()
    assert data["answer"]["correct"] is True and data["answer"]["points"] == 1417
    assert data["answer"]["correct_answer"] == "Adrenaline"
    assert data["finished"] is False
    # The server marked it, not the phone.
    assert arena.rpc_calls[-1][0] == "arena_answer_room_question"
    assert arena.rpc_calls[-1][1]["correct"] is True

    retry = client.post(f"/v1/arena/rooms/{rid}/answer", headers=auth("good"), json={
        "question_id": "q-saq", "answer": "adrenaline",
        "client_answer_id": client_id})
    assert retry.status_code == 200
    assert retry.json()["answer"]["points"] == 1417
    assert arena.rooms[rid]["members"][U1]["score"] == 1417

    after = client.get(f"/v1/arena/rooms/{rid}", headers=auth("good")).json()
    assert after["question"] is None
    assert after["your_answer"]["correct"] is True
    assert after["you"]["answered_current"] is True

    left_guest = client.post(f"/v1/arena/rooms/{rid}/leave", headers=auth("good"))
    assert left_guest.status_code == 200
    assert left_guest.json() == {"left": True, "room_ended": False, "status": "playing"}
    assert client.get(f"/v1/arena/rooms/{rid}", headers=auth("good")).status_code == 403

    host_left = client.post(f"/v1/arena/rooms/{rid}/leave", headers=auth("rich"))
    assert host_left.json()["room_ended"] is True and host_left.json()["status"] == "cancelled"
    assert arena.rooms[rid]["status"] == "cancelled"


def test_end_reveal_hides_verdict_until_finished(client, arena):
    rid = client.post("/v1/arena/rooms", headers=auth("rich"), json={
        "name": "Test room",
        "units": ["arena-u"], "question_count": 1,
        "seconds_per_question": 20, "reveal_mode": "end"}).json()["room"]["id"]
    code = arena.rooms[rid]["code"]
    client.post("/v1/arena/rooms/join", headers=auth("good"), json={"code": code})
    client.post(f"/v1/arena/rooms/{rid}/start", headers=auth("rich"))
    arena.advance(5)
    client.get(f"/v1/arena/rooms/{rid}", headers=auth("good"))

    client_id = str(uuid.uuid4())
    answer = client.post(f"/v1/arena/rooms/{rid}/answer", headers=auth("good"), json={
        "question_id": "q-saq", "answer": "Adrenaline",
        "client_answer_id": client_id})
    assert answer.status_code == 200, answer.text
    payload = answer.json()
    assert payload["answer"]["submitted"] is True
    assert "correct" not in payload["answer"]
    assert "correct_answer" not in payload["answer"]
    assert "explanation" not in payload["answer"]
    assert "Adrenaline" not in answer.text and "points" not in payload["answer"]

    # The live state also withholds the verdict, scores and keys.
    live = client.get(f"/v1/arena/rooms/{rid}", headers=auth("good"))
    assert live.status_code == 200
    state = live.json()
    assert state["your_answer"]["submitted"] is True
    assert "correct" not in state["your_answer"]
    assert "score" not in state["you"] and "score" not in state["players"][0]
    assert "Adrenaline" not in live.text

    arena.rooms[rid]["status"] = "finished"
    finished = client.get(f"/v1/arena/rooms/{rid}", headers=auth("good")).json()
    assert finished["results"][0]["is_you"] is True
    assert finished["results"][0]["score"] == 1417
    # A retry after the end reveals the saved verdict.
    retry = client.post(f"/v1/arena/rooms/{rid}/answer", headers=auth("good"), json={
        "question_id": "q-saq", "answer": "Adrenaline",
        "client_answer_id": client_id}).json()
    assert retry["answer"]["correct"] is True


def test_live_room_input_validation_and_missing_room(client):
    assert client.post("/v1/arena/rooms", headers=auth("rich"), json={
        "name": "Test room",
        "question_count": 2, "seconds_per_question": 30}).status_code == 422
    assert client.post("/v1/arena/rooms", headers=auth("rich"), json={
        "name": "Test room",
        "topics": ["arena-tg"], "question_count": 0,
        "seconds_per_question": 30}).status_code == 422
    assert client.post("/v1/arena/rooms", headers=auth("rich"), json={
        "name": "Test room",
        "topics": ["arena-tg"], "question_count": 2,
        "seconds_per_question": 30, "reveal_mode": "later"}).status_code == 422
    assert client.post("/v1/arena/rooms", headers=auth("rich"), json={
        "name": "Test room",
        "topics": ["arena-tg"], "question_count": 2,
        "seconds_per_question": 30}).status_code == 200
    missing = "00000000-0000-0000-0000-000000000099"
    assert client.post("/v1/arena/rooms/join", headers=auth("good"),
                       json={"code": "ACDF34"}).status_code == 404
    assert client.post("/v1/arena/rooms/join", headers=auth("good"),
                       json={"code": "abc"}).status_code == 422
    assert client.get(f"/v1/arena/rooms/{missing}", headers=auth("good")).status_code == 404
    assert client.post(f"/v1/arena/rooms/{missing}/start",
                       headers=auth("good")).status_code == 404
    assert client.post("/v1/arena/rooms", headers=auth("rich"), json={
        "name": "Test room",
        "topics": ["arena-tg"], "question_count": 51,
        "seconds_per_question": 30, "reveal_mode": "each"}).status_code == 422


# ------------------------------------------------------------- hints
def _hint_pairs(messages: list[dict]) -> set[tuple[str, str]]:
    return {(m["payload"]["kind"], m["topic"]) for m in messages}


def _assert_hint_shape(messages: list[dict]) -> None:
    assert messages
    for message in messages:
        assert set(message) == {"topic", "event", "payload", "private"}
        assert message["event"] == "hint" and message["private"] is True
        assert set(message["payload"]) == {"kind", "at"}
        assert datetime.fromisoformat(message["payload"]["at"]).tzinfo is not None
        # Refresh hints carry no answers, question text or account details.
        text = json.dumps(message).lower()
        assert "@" not in text and "adrenaline" not in text and "atenolol" not in text


def test_live_room_mutations_broadcast_private_refresh_hints(client, arena):
    created = client.post("/v1/arena/rooms", headers=auth("rich"), json={
        "name": "Test room",
        "topics": ["arena-tg"], "question_count": 2,
        "seconds_per_question": 30, "reveal_mode": "each"})
    assert created.status_code == 200, created.text
    rid = created.json()["room"]["id"]
    assert _hint_pairs(arena.broadcasts) == {
        ("room_created", f"arena:room:{rid}"),
        ("room_created", f"arena:user:{U2}"),
    }

    before = len(arena.broadcasts)
    joined = client.post("/v1/arena/rooms/join", headers=auth("good"),
                         json={"code": created.json()["room"]["code"]})
    assert joined.status_code == 200
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("room_joined", f"arena:room:{rid}"),
        ("room_joined", f"arena:user:{U1}"),
    }

    before = len(arena.broadcasts)
    started = client.post(f"/v1/arena/rooms/{rid}/start", headers=auth("rich"))
    assert started.status_code == 200
    assert started.json()["room"]["current_index"] == 0
    assert started.json()["question"] is None
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("room_started", f"arena:room:{rid}"),
    }

    arena.advance(5)
    before = len(arena.broadcasts)
    live = client.get(f"/v1/arena/rooms/{rid}", headers=auth("rich")).json()
    question_id = live["question"]["id"]
    answer = client.post(f"/v1/arena/rooms/{rid}/answer", headers=auth("good"), json={
        "question_id": question_id, "answer": "wrong",
        "client_answer_id": str(uuid.uuid4())})
    assert answer.status_code == 200
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("room_answered", f"arena:room:{rid}"),
    }

    before = len(arena.broadcasts)
    left = client.post(f"/v1/arena/rooms/{rid}/leave", headers=auth("good"))
    assert left.status_code == 200
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("room_left", f"arena:room:{rid}"),
        ("room_left", f"arena:user:{U1}"),
    }

    before = len(arena.broadcasts)
    ended = client.post(f"/v1/arena/rooms/{rid}/leave", headers=auth("rich"))
    assert ended.status_code == 200 and ended.json()["room_ended"] is True
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("room_left", f"arena:room:{rid}"),
        ("room_left", f"arena:user:{U2}"),
    }
    _assert_hint_shape(arena.broadcasts)
    assert all(h["apikey"] == "secret-key" for h in arena.broadcast_headers)


def test_squad_and_challenge_mutations_broadcast_private_refresh_hints(client, arena):
    created = client.post("/v1/arena/squads", headers=auth("good"),
                          json={"name": "Hints"}).json()
    sid = created["squad"]["id"]
    assert _hint_pairs(arena.broadcasts) == {
        ("squad_created", f"arena:squad:{sid}"),
        ("squad_created", f"arena:user:{U1}"),
    }

    before = len(arena.broadcasts)
    joined = client.post("/v1/arena/squads/join", headers=auth("rich"),
                         json={"code": created["squad"]["invite_code"]})
    assert joined.status_code == 200
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("squad_joined", f"arena:squad:{sid}"),
        ("squad_joined", f"arena:user:{U2}"),
    }

    before = len(arena.broadcasts)
    client.post(f"/v1/arena/squads/{sid}/update", headers=auth("good"),
                json={"name": "Hints Two"})
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("squad_updated", f"arena:squad:{sid}"),
    }

    before = len(arena.broadcasts)
    proposed = client.post(f"/v1/arena/squads/{sid}/challenges", headers=auth("rich"),
                           json={"topics": ["arena-tg"], "question_count": 2,
                                 "deadline": future()}).json()
    cid = proposed["id"]
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("challenge_proposed", f"arena:squad:{sid}"),
        ("challenge_proposed", f"arena:user:{U2}"),
    }

    before = len(arena.broadcasts)
    decided = client.post(f"/v1/arena/challenges/{cid}/decide", headers=auth("good"),
                          json={"approve": True})
    assert decided.status_code == 200
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("challenge_decided", f"arena:squad:{sid}"),
        ("challenge_decided", f"arena:user:{U2}"),
    }

    before = len(arena.broadcasts)
    started = client.post(f"/v1/arena/challenges/{cid}/start", headers=auth("rich"))
    assert started.status_code == 200
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("challenge_started", f"arena:squad:{sid}"),
        ("challenge_started", f"arena:user:{U2}"),
    }

    before = len(arena.broadcasts)
    question = client.get(f"/v1/arena/challenges/{cid}/question", headers=auth("rich")).json()
    answered = client.post(f"/v1/arena/challenges/{cid}/answer", headers=auth("rich"), json={
        "question_id": question["question"]["id"], "answer": "wrong",
        "client_answer_id": str(uuid.uuid4())})
    assert answered.status_code == 200
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("challenge_answered", f"arena:user:{U2}"),
    }

    before = len(arena.broadcasts)
    client.post("/v1/arena/notices/read", headers=auth("rich"), json={})
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("notices_read", f"arena:user:{U2}"),
    }

    before = len(arena.broadcasts)
    client.post("/v1/arena/blocks", headers=auth("good"), json={"user_id": U2})
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("block_added", f"arena:user:{U1}"),
    }

    before = len(arena.broadcasts)
    client.post("/v1/arena/blocks/remove", headers=auth("good"), json={"user_id": U2})
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("block_removed", f"arena:user:{U1}"),
    }

    before = len(arena.broadcasts)
    reported = client.post("/v1/arena/reports", headers=auth("good"), json={
        "source": "squad", "source_id": sid, "user_id": U2,
        "reason": "spam", "note": "lots of messages"})
    assert reported.status_code == 200
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("report_submitted", f"arena:user:{U1}"),
    }

    before = len(arena.broadcasts)
    left = client.post(f"/v1/arena/squads/{sid}/leave", headers=auth("good"))
    assert left.status_code == 200 and left.json()["new_owner_id"] == U2
    assert _hint_pairs(arena.broadcasts[before:]) == {
        ("squad_left", f"arena:squad:{sid}"),
        ("squad_left", f"arena:user:{U1}"),
        ("squad_left", f"arena:user:{U2}"),
    }
    _assert_hint_shape(arena.broadcasts)


def test_a_broadcast_failure_never_fails_the_arena_change(client, arena, caplog):
    import logging
    arena.broadcast_status = 503
    with caplog.at_level(logging.WARNING, logger="brainwake.store"):
        created = client.post("/v1/arena/squads", headers=auth("good"),
                              json={"name": "Still saved"})
        assert created.status_code == 200
        assert created.json()["squad"]["name"] == "Still saved"
        assert arena.broadcasts == []
        arena.broadcast_status = -1
        other = client.post("/v1/arena/squads", headers=auth("good"),
                            json={"name": "Also saved"})
        assert other.status_code == 200
        assert other.json()["squad"]["name"] == "Also saved"
    warnings = [r.getMessage() for r in caplog.records
                if r.name == "brainwake.store" and r.levelname == "WARNING"]
    assert any("squad_created" in w and "503" in w for w in warnings)
    assert any("squad_created" in w and "StoreError" in w for w in warnings)


# ------------------------------------------------------- usernames/names
def test_username_status_and_changes(client, arena):
    status = client.get("/v1/arena/status", headers=auth("good")).json()
    assert status["username"] == "ama_1" and status["finished_room_hours"] == 24
    changed = client.post("/v1/arena/username", headers=auth("other"),
                          json={"username": "  kofi_3  "})
    assert changed.status_code == 200, changed.text
    assert changed.json() == {"username": "kofi_3"}
    assert arena.rpc_calls[-1][0] == "arena_set_username"
    assert ("username_set", f"arena:user:{U3}") in _hint_pairs(arena.broadcasts)
    assert client.post("/v1/arena/username", headers=auth("good"),
                       json={"username": "bad name"}).status_code == 400
    assert client.post("/v1/arena/username", headers=auth("good"),
                       json={"username": "bora_2"}).status_code == 409
    assert client.post("/v1/arena/username", headers=auth("good"),
                       json={"username": ""}).status_code == 422
    assert client.post("/v1/arena/username", json={"username": "abc"}).status_code == 401


def test_room_needs_name_and_returns_share_link(client, arena):
    assert client.post("/v1/arena/rooms", headers=auth("rich"), json={
        "topics": ["arena-tg"], "question_count": 2,
        "seconds_per_question": 30}).status_code == 422
    assert client.post("/v1/arena/rooms", headers=auth("rich"), json={
        "name": "   ", "topics": ["arena-tg"], "question_count": 2,
        "seconds_per_question": 30}).status_code == 422
    created = client.post("/v1/arena/rooms", headers=auth("rich"), json={
        "name": "  Friday Night Quiz  ", "topics": ["arena-tg"],
        "question_count": 2, "seconds_per_question": 30, "reveal_mode": "each"})
    assert created.status_code == 200, created.text
    room = created.json()["room"]
    assert room["name"] == "Friday Night Quiz"
    assert room["share_url"] == (
        f"https://brainoclock.onrender.com/join.html?room={room['code']}")
    listed = client.get("/v1/arena/rooms", headers=auth("rich")).json()["rooms"]
    assert listed[0]["name"] == "Friday Night Quiz"
    assert listed[0]["share_url"] == room["share_url"]
    # The host alone cannot start a live game.
    assert client.post(f"/v1/arena/rooms/{room['id']}/start",
                       headers=auth("rich")).status_code == 400
    joined = client.post("/v1/arena/rooms/join", headers=auth("good"),
                         json={"code": room["code"]})
    assert joined.status_code == 200
    assert client.post(f"/v1/arena/rooms/{room['id']}/start",
                       headers=auth("rich")).status_code == 200


def test_room_rematch_review_and_history(client, arena):
    created = client.post("/v1/arena/rooms", headers=auth("rich"), json={
        "name": "Replay", "topics": ["arena-tg"], "question_count": 2,
        "seconds_per_question": 30, "reveal_mode": "each"}).json()
    rid, code = created["room"]["id"], created["room"]["code"]
    client.post("/v1/arena/rooms/join", headers=auth("good"), json={"code": code})
    client.post(f"/v1/arena/rooms/{rid}/start", headers=auth("rich"))
    arena.advance(5)
    first_q = client.get(f"/v1/arena/rooms/{rid}", headers=auth("good")).json()["question"]
    assert client.post(f"/v1/arena/rooms/{rid}/answer", headers=auth("good"), json={
        "question_id": first_q["id"], "answer": "Adrenaline",
        "client_answer_id": str(uuid.uuid4())}).status_code == 200
    # A running room cannot be reviewed or rematched yet.
    assert client.get(f"/v1/arena/rooms/{rid}/review",
                      headers=auth("good")).status_code == 400
    assert client.post(f"/v1/arena/rooms/{rid}/rematch", headers=auth("rich"),
                       json={"topics": ["arena-tg"], "question_count": 1,
                             "seconds_per_question": 15}).status_code == 400
    arena.rooms[rid]["status"] = "finished"
    arena.rooms[rid]["finished_at"] = "2026-12-23T10:02:00+00:00"

    history = client.get("/v1/arena/history", headers=auth("good"))
    assert history.status_code == 200
    rows = history.json()["rooms"]
    assert rows[0]["id"] == rid and rows[0]["name"] == "Replay"
    assert rows[0]["can_review"] is True and rows[0]["kind"] == "room"

    review = client.get(f"/v1/arena/rooms/{rid}/review", headers=auth("good"))
    assert review.status_code == 200
    body = review.json()
    assert len(body["questions"]) == 2
    assert body["questions"][0]["correct_answer"] == "Adrenaline"
    assert body["questions"][0]["your_answer"]["correct"] is True

    before = len(arena.broadcasts)
    assert client.post(f"/v1/arena/rooms/{rid}/rematch", headers=auth("good"),
                       json={"topics": ["arena-tg"], "question_count": 1,
                             "seconds_per_question": 15}).status_code == 403
    rematch = client.post(f"/v1/arena/rooms/{rid}/rematch", headers=auth("rich"),
                          json={"topics": ["arena-tg"], "question_count": 1,
                                "seconds_per_question": 15, "reveal_mode": "end"})
    assert rematch.status_code == 200, rematch.text
    fresh = rematch.json()
    assert fresh["room"]["id"] == rid and fresh["room"]["code"] == code
    assert fresh["room"]["status"] == "playing"
    assert fresh["room"]["name"] == "Replay"
    assert fresh["room"]["question_count"] == 1
    assert fresh["room"]["reveal_mode"] == "end"
    assert fresh["room"]["attempt"] == 2
    assert fresh["room"]["current_index"] == 0
    assert fresh["room"]["starts_at"] is not None
    assert fresh["question"] is None
    assert arena.rooms[rid]["members"][U2]["score"] == 0
    assert arena.rooms[rid]["members"][U1]["score"] == 0
    assert ("room_rematched", f"arena:room:{rid}") in _hint_pairs(arena.broadcasts[before:])

    # Both attempts are listed: the archived first game and the live rematch.
    history = client.get("/v1/arena/history", headers=auth("good")).json()["rooms"]
    archived_row = next(r for r in history
                        if r["room_id"] == rid and r["attempt"] == 1)
    live_row = next(r for r in history
                    if r["room_id"] == rid and r["attempt"] == 2)
    assert archived_row["id"] != rid and archived_row["attempt_id"] == archived_row["id"]
    assert archived_row["can_review"] is True and archived_row["your_score"] == 1417
    assert live_row["id"] == rid and live_row["attempt_id"] is None
    assert live_row["can_review"] is False
    archive_id = archived_row["id"]

    # The archived attempt is still reviewable by id or query parameter, and
    # the running rematch does not replace it in history.
    for path in (f"/v1/arena/rooms/{rid}/review?attempt={archive_id}",
                 f"/v1/arena/rooms/{archive_id}/review"):
        old = client.get(path, headers=auth("good"))
        assert old.status_code == 200, old.text
        old_body = old.json()
        assert old_body["room"]["id"] == rid
        assert old_body["room"]["attempt"] == 1
        assert old_body["room"]["attempt_id"] == archive_id
        assert len(old_body["questions"]) == 2
        assert old_body["questions"][0]["correct_answer"] == "Adrenaline"
        assert old_body["questions"][0]["your_answer"]["correct"] is True
    assert client.get(f"/v1/arena/rooms/{rid}/review?attempt={archive_id}",
                      headers=auth("other")).status_code == 403
    assert client.get(f"/v1/arena/rooms/{rid}/review",
                      headers=auth("good")).status_code == 400

    # Finishing the rematch keeps both attempts, each reviewable separately.
    arena.advance(5)
    client.get(f"/v1/arena/rooms/{rid}", headers=auth("good"))
    arena.rooms[rid]["status"] = "finished"
    arena.rooms[rid]["finished_at"] = arena._iso()
    history = client.get("/v1/arena/history", headers=auth("good")).json()["rooms"]
    attempts = [r for r in history if r["room_id"] == rid]
    assert sorted(r["attempt"] for r in attempts) == [1, 2]
    assert all(r["can_review"] for r in attempts)
    latest = client.get(f"/v1/arena/rooms/{rid}/review", headers=auth("good"))
    assert latest.status_code == 200
    assert latest.json()["room"]["attempt"] == 2
    assert len(latest.json()["questions"]) == 1
    again = client.get(f"/v1/arena/rooms/{rid}/review?attempt={archive_id}",
                       headers=auth("good"))
    assert again.status_code == 200
    assert len(again.json()["questions"]) == 2


def test_reveal_holds_five_seconds_and_late_answer_holds(client, arena):
    created = client.post("/v1/arena/rooms", headers=auth("rich"), json={
        "name": "Hold", "topics": ["arena-tg"], "question_count": 2,
        "seconds_per_question": 5, "reveal_mode": "each"}).json()
    rid, code = created["room"]["id"], created["room"]["code"]
    client.post("/v1/arena/rooms/join", headers=auth("good"), json={"code": code})
    client.post(f"/v1/arena/rooms/{rid}/start", headers=auth("rich"))
    arena.advance(5)

    for who, answer in (("good", "Adrenaline"), ("rich", "Adrenaline")):
        q = client.get(f"/v1/arena/rooms/{rid}", headers=auth(who)).json()["question"]
        assert q["id"] == "q-saq"
        res = client.post(f"/v1/arena/rooms/{rid}/answer", headers=auth(who), json={
            "question_id": q["id"], "answer": answer,
            "client_answer_id": str(uuid.uuid4())})
        assert res.status_code == 200, res.text

    # Everyone answered, but the revealed answer stays up for five seconds.
    held = client.get(f"/v1/arena/rooms/{rid}", headers=auth("good")).json()
    assert held["room"]["current_index"] == 1
    assert held["your_answer"]["submitted"] is True
    assert held["your_answer"]["correct"] is True
    assert held["your_answer"]["correct_answer"] == "Adrenaline"
    arena.advance(4)
    still = client.get(f"/v1/arena/rooms/{rid}", headers=auth("good")).json()
    assert still["room"]["current_index"] == 1
    assert still["your_answer"]["correct_answer"] == "Adrenaline"
    arena.advance(1.1)
    nxt = client.get(f"/v1/arena/rooms/{rid}", headers=auth("good")).json()
    assert nxt["room"]["current_index"] == 2
    assert nxt["question"]["id"] == "q-mcq"

    # A late answer inside the one-second grace still keeps its reveal for
    # five seconds even after the timer has run out.
    arena.advance(5.8)
    q2 = client.get(f"/v1/arena/rooms/{rid}", headers=auth("good")).json()["question"]
    assert q2["id"] == "q-mcq"
    late = client.post(f"/v1/arena/rooms/{rid}/answer", headers=auth("good"), json={
        "question_id": "q-mcq", "answer": "Atenolol",
        "client_answer_id": str(uuid.uuid4())})
    assert late.status_code == 200, late.text
    arena.advance(1)
    revealed = client.get(f"/v1/arena/rooms/{rid}", headers=auth("good")).json()
    assert revealed["room"]["current_index"] == 2
    assert revealed["your_answer"]["correct_answer"] == "Atenolol"
    assert revealed["your_answer"]["correct"] is True
    arena.advance(3.8)
    waiting = client.get(f"/v1/arena/rooms/{rid}", headers=auth("good")).json()
    assert waiting["room"]["current_index"] == 2
    assert waiting["room"]["status"] == "playing"
    arena.advance(0.3)
    ended = client.get(f"/v1/arena/rooms/{rid}", headers=auth("good")).json()
    assert ended["room"]["status"] == "finished"
    assert ended["results"][0]["is_you"] is True
    assert ended["results"][0]["score"] > 0


def test_host_updates_lobby_room_settings(client, arena):
    created = client.post("/v1/arena/rooms", headers=auth("rich"), json={
        "name": "Before", "topics": ["arena-tg"], "question_count": 2,
        "seconds_per_question": 30, "reveal_mode": "each"})
    assert created.status_code == 200, created.text
    room = created.json()["room"]
    rid, code, share = room["id"], room["code"], room["share_url"]
    client.post("/v1/arena/rooms/join", headers=auth("good"), json={"code": code})

    edit = {"name": "  After  ", "topics": ["arena-tp"], "question_count": 3,
            "seconds_per_question": 45, "reveal_mode": "end"}
    assert client.post(f"/v1/arena/rooms/{rid}/update", headers=auth("good"),
                       json=edit).status_code == 403

    before = len(arena.broadcasts)
    updated = client.post(f"/v1/arena/rooms/{rid}/update", headers=auth("rich"),
                          json=edit)
    assert updated.status_code == 200, updated.text
    edited = updated.json()
    assert edited["room"]["id"] == rid and edited["room"]["code"] == code
    assert edited["room"]["share_url"] == share
    assert edited["room"]["name"] == "After"
    assert edited["room"]["question_count"] == 3
    assert edited["room"]["seconds_per_question"] == 45
    assert edited["room"]["reveal_mode"] == "end"
    assert edited["room"]["topics"] == ["arena-tp"]
    assert edited["room"]["units"] == []
    assert edited["room"]["is_host"] is True
    assert len(edited["players"]) == 2
    assert ("room_updated", f"arena:room:{rid}") in _hint_pairs(arena.broadcasts[before:])

    again = client.get(f"/v1/arena/rooms/{rid}", headers=auth("good")).json()
    assert again["room"]["id"] == rid and again["room"]["name"] == "After"
    assert again["room"]["question_count"] == 3
    listed = client.get("/v1/arena/rooms", headers=auth("rich")).json()["rooms"]
    assert any(row["id"] == rid and row["name"] == "After" for row in listed)

    # Omitting the name keeps the current one.
    keep_name = {"topics": ["arena-tg"], "question_count": 1,
                 "seconds_per_question": 20, "reveal_mode": "each"}
    renamed = client.post(f"/v1/arena/rooms/{rid}/update", headers=auth("rich"),
                          json=keep_name)
    assert renamed.status_code == 200 and renamed.json()["room"]["name"] == "After"
    assert renamed.json()["room"]["question_count"] == 1

    assert client.post(f"/v1/arena/rooms/{rid}/update", headers=auth("rich"), json={
        "topics": ["arena-tg"], "question_count": 0,
        "seconds_per_question": 20}).status_code == 422
    bad_topic = client.post(f"/v1/arena/rooms/{rid}/update", headers=auth("rich"), json={
        "topics": ["not-a-topic"], "question_count": 1,
        "seconds_per_question": 20})
    assert bad_topic.status_code == 400
    missing = "00000000-0000-0000-0000-000000000099"
    assert client.post(f"/v1/arena/rooms/{missing}/update", headers=auth("rich"),
                       json=keep_name).status_code == 404

    # Once the game starts, lobby edits are refused.
    assert client.post(f"/v1/arena/rooms/{rid}/start", headers=auth("rich")).status_code == 200
    assert client.post(f"/v1/arena/rooms/{rid}/update", headers=auth("rich"),
                       json=keep_name).status_code == 400


def test_challenge_review_and_history(client, arena):
    sid = client.post("/v1/arena/squads", headers=auth("good"),
                      json={"name": "Reviewers"}).json()["squad"]["id"]
    cid = client.post(f"/v1/arena/squads/{sid}/challenges", headers=auth("good"),
                      json={"topics": ["arena-tg"], "question_count": 2,
                            "deadline": future()}).json()["id"]
    client.post(f"/v1/arena/challenges/{cid}/start", headers=auth("good"))
    for _ in range(2):
        q = client.get(f"/v1/arena/challenges/{cid}/question",
                       headers=auth("good")).json()["question"]
        client.post(f"/v1/arena/challenges/{cid}/answer", headers=auth("good"), json={
            "question_id": q["id"],
            "answer": "Adrenaline" if q["id"] == "q-saq" else "Atenolol",
            "client_answer_id": str(uuid.uuid4())})
    history = client.get("/v1/arena/history", headers=auth("good")).json()
    row = next(r for r in history["challenges"] if r["challenge_id"] == cid)
    assert row["can_review"] is True and row["squad_name"] == "Reviewers"
    review = client.get(f"/v1/arena/challenges/{cid}/review", headers=auth("good"))
    assert review.status_code == 200, review.text
    body = review.json()
    assert body["challenge"]["id"] == cid
    assert body["play"]["status"] == "finished"
    assert len(body["questions"]) == 2
    assert body["questions"][0]["correct_answer"] == "Adrenaline"
    assert body["questions"][0]["your_answer"]["correct"] is True
    # Another squad member who did not play gets 404.
    client.post("/v1/arena/squads/join", headers=auth("rich"),
                json={"code": arena.squads[sid]["invite_code"]})
    assert client.get(f"/v1/arena/challenges/{cid}/review",
                      headers=auth("rich")).status_code == 404


# --------------------------------------------------------------- squads
def test_squad_chat_permissions_and_delete(client, arena):
    sid = client.post("/v1/arena/squads", headers=auth("good"),
                      json={"name": "Chatty"}).json()["squad"]["id"]
    code = arena.squads[sid]["invite_code"]
    client.post("/v1/arena/squads/join", headers=auth("rich"), json={"code": code})
    # Non-members cannot read or send.
    assert client.get(f"/v1/arena/squads/{sid}/messages",
                      headers=auth("other")).status_code == 403
    assert client.post(f"/v1/arena/squads/{sid}/messages", headers=auth("other"),
                       json={"body": "hello"}).status_code == 403
    assert client.post(f"/v1/arena/squads/{sid}/messages", headers=auth("good"),
                       json={"body": ""}).status_code == 422
    assert client.post(f"/v1/arena/squads/{sid}/messages", headers=auth("good"),
                       json={"body": "x" * 1001}).status_code == 422
    before = len(arena.broadcasts)
    sent = client.post(f"/v1/arena/squads/{sid}/messages", headers=auth("rich"),
                       json={"body": "  Anyone revising tonight?  "})
    assert sent.status_code == 200, sent.text
    msg = sent.json()["message"]
    assert msg["body"] == "Anyone revising tonight?"
    assert msg["is_you"] is True and msg["can_delete"] is False
    assert ("squad_message_sent", f"arena:squad:{sid}") in _hint_pairs(arena.broadcasts[before:])
    listed = client.get(f"/v1/arena/squads/{sid}/messages", headers=auth("good"))
    assert listed.status_code == 200
    rows = listed.json()["messages"]
    assert len(rows) == 1 and rows[0]["can_delete"] is True
    assert rows[0]["display_name"] == "Bora"
    # A member cannot delete the owner's or anyone else's message.
    owner_msg = client.post(f"/v1/arena/squads/{sid}/messages", headers=auth("good"),
                            json={"body": "Yes!"}).json()["message"]
    assert client.delete(f"/v1/arena/squads/{sid}/messages/{owner_msg['id']}",
                         headers=auth("rich")).status_code == 403
    before = len(arena.broadcasts)
    deleted = client.delete(f"/v1/arena/squads/{sid}/messages/{msg['id']}",
                            headers=auth("good"))
    assert deleted.status_code == 200 and deleted.json()["deleted"] is True
    assert ("squad_message_deleted", f"arena:squad:{sid}") in _hint_pairs(arena.broadcasts[before:])
    assert len(client.get(f"/v1/arena/squads/{sid}/messages",
                          headers=auth("good")).json()["messages"]) == 1


def test_squad_member_removal_and_cleanup(client, arena):
    sid = client.post("/v1/arena/squads", headers=auth("good"),
                      json={"name": "Cleanup"}).json()["squad"]["id"]
    code = arena.squads[sid]["invite_code"]
    for key in ("rich", "other"):
        client.post("/v1/arena/squads/join", headers=auth(key), json={"code": code})
    client.post(f"/v1/arena/squads/{sid}/messages", headers=auth("rich"),
                json={"body": "leaving soon"})
    cid = client.post(f"/v1/arena/squads/{sid}/challenges", headers=auth("good"),
                      json={"topics": ["arena-tg"], "question_count": 1,
                            "deadline": future()}).json()["id"]
    client.post(f"/v1/arena/challenges/{cid}/start", headers=auth("rich"))
    # A plain member cannot remove someone else.
    assert client.post(f"/v1/arena/squads/{sid}/members/{U3}/remove",
                       headers=auth("rich")).status_code == 403
    # The owner is never removed.
    assert client.post(f"/v1/arena/squads/{sid}/members/{U1}/remove",
                       headers=auth("good")).status_code == 400
    before = len(arena.broadcasts)
    removed = client.post(f"/v1/arena/squads/{sid}/members/{U2}/remove",
                          headers=auth("good"))
    assert removed.status_code == 200, removed.text
    assert removed.json() == {"removed": True, "user_id": U2}
    assert {("squad_member_removed", f"arena:squad:{sid}"),
            ("squad_member_removed", f"arena:user:{U2}")} == {
                p for p in _hint_pairs(arena.broadcasts[before:])
                if p[0] == "squad_member_removed"}
    assert client.get(f"/v1/arena/squads/{sid}", headers=auth("rich")).status_code == 403
    assert client.get(f"/v1/arena/squads/{sid}/messages",
                      headers=auth("rich")).status_code == 403
    # Removed member's messages/plays are gone, remaining members stay.
    remaining = client.get(f"/v1/arena/squads/{sid}/messages",
                           headers=auth("good")).json()["messages"]
    assert remaining == []
    assert U3 in arena.members[sid] and U1 in arena.members[sid]
    # An app admin can also remove members.
    arena.profiles[U3]["role"] = "admin"
    assert client.post(f"/v1/arena/squads/{sid}/members/{U1}/remove",
                       headers=auth("other")).status_code == 400
    other_sid = client.post("/v1/arena/squads", headers=auth("other"),
                            json={"name": "Admin test"}).json()["squad"]["id"]
    client.post("/v1/arena/squads/join", headers=auth("good"),
                json={"code": arena.squads[other_sid]["invite_code"]})
    done = client.post(f"/v1/arena/squads/{other_sid}/members/{U1}/remove",
                       headers=auth("other"))
    assert done.status_code == 200
    assert U1 not in arena.members[other_sid]
