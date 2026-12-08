from sqlalchemy import String, cast, or_
from sqlalchemy.orm import Session
from app.models.audit import AuditLog
from app.schemas.audit import AuditLogCreate


def _apply_audit_search(query, search: str | None):
    term = (search or "").strip()
    if not term:
        return query
    pattern = f"%{term}%"
    filters = [
        AuditLog.action.ilike(pattern),
        AuditLog.entity_type.ilike(pattern),
        AuditLog.ip_address.ilike(pattern),
        cast(AuditLog.metadata_info, String).ilike(pattern),
    ]
    if term.isdigit():
        num_val = int(term)
        filters.extend([
            AuditLog.id == num_val,
            AuditLog.entity_id == num_val,
            AuditLog.user_id == num_val,
        ])
    return query.filter(or_(*filters))


def get_audit_logs(db: Session, skip: int = 0, limit: int = 100, search: str | None = None):
    query = _apply_audit_search(db.query(AuditLog), search)
    return query.order_by(AuditLog.created_at.desc(), AuditLog.id.desc()).offset(skip).limit(limit).all()


def count_audit_logs(db: Session, search: str | None = None) -> int:
    query = _apply_audit_search(db.query(AuditLog), search)
    return query.count()

def create_audit_log(db: Session, audit_log: AuditLogCreate):
    db_audit = AuditLog(
        user_id=audit_log.user_id,
        action=audit_log.action,
        entity_type=audit_log.entity_type,
        entity_id=audit_log.entity_id,
        ip_address=audit_log.ip_address,
        user_agent=audit_log.user_agent,
        metadata_info=audit_log.metadata_info
    )
    db.add(db_audit)
    db.commit()
    db.refresh(db_audit)
    return db_audit
