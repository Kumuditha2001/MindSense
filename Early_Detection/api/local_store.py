"""
Local storage for MindSense Early Detection - no internet and no Firebase needed.

It has the same functions as firestore_client.py, so main.py works with either one.
Everything is saved in ONE SQLite file: Early_Detection/mindsense_local.db
"""

import json
import os
import sqlite3
import uuid

DB_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mindsense_local.db")


def _connect():
    conn = sqlite3.connect(DB_PATH)
    conn.execute(
        """CREATE TABLE IF NOT EXISTS documents (
               seq INTEGER PRIMARY KEY AUTOINCREMENT,
               collection_path TEXT NOT NULL,
               doc_id TEXT NOT NULL,
               data TEXT NOT NULL,
               UNIQUE (collection_path, doc_id)
           )"""
    )
    return conn


def _collection_path(collection, parent):
    return f"{parent}/{collection}" if parent else collection


def create_document(collection, data, doc_id=None, parent=None):
    """Saves a new document and returns it (with an 'id' key)."""
    path = _collection_path(collection, parent)
    new_id = doc_id or uuid.uuid4().hex[:20]
    conn = _connect()
    try:
        conn.execute(
            "INSERT INTO documents (collection_path, doc_id, data) VALUES (?, ?, ?)",
            (path, new_id, json.dumps(data)),
        )
        conn.commit()
    finally:
        conn.close()
    result = dict(data)
    result["id"] = new_id
    return result


def get_document(path):
    """path example: 'patients/abc123' or 'auth_tokens/<token>'. Returns None if missing."""
    collection_path, _, doc_id = path.rpartition("/")
    conn = _connect()
    try:
        row = conn.execute(
            "SELECT data FROM documents WHERE collection_path = ? AND doc_id = ?",
            (collection_path, doc_id),
        ).fetchone()
    finally:
        conn.close()
    if row is None:
        return None
    result = json.loads(row[0])
    result["id"] = doc_id
    return result


def delete_document(path):
    collection_path, _, doc_id = path.rpartition("/")
    conn = _connect()
    try:
        conn.execute(
            "DELETE FROM documents WHERE collection_path = ? AND doc_id = ?",
            (collection_path, doc_id),
        )
        conn.commit()
    finally:
        conn.close()


def query_collection(collection, field=None, op="EQUAL", value=None,
                     order_by=None, parent=None, limit=None):
    """Returns the documents of a (sub)collection, optionally filtered and sorted.
    Only the EQUAL filter is supported. Rows with the same sort value keep the
    order in which they were saved."""
    if field is not None and op != "EQUAL":
        raise ValueError("Only the EQUAL filter is supported")

    path = _collection_path(collection, parent)
    conn = _connect()
    try:
        rows = conn.execute(
            "SELECT doc_id, data FROM documents WHERE collection_path = ? ORDER BY seq",
            (path,),
        ).fetchall()
    finally:
        conn.close()

    results = []
    for doc_id, raw in rows:
        doc = json.loads(raw)
        doc["id"] = doc_id
        if field is not None and doc.get(field) != value:
            continue
        results.append(doc)

    if order_by:
        results.sort(key=lambda d: (d.get(order_by) is None, str(d.get(order_by) or "")))
    if limit:
        results = results[:limit]
    return results