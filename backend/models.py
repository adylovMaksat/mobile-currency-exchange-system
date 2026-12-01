
from sqlalchemy import (
    Column, Integer, String, ForeignKey,
    Numeric, DateTime, UniqueConstraint
)
from sqlalchemy.sql import func
from database import Base


class User(Base):
    __tablename__ = "users"

    id = Column(Integer, primary_key=True, index=True)
    email = Column(String, unique=True, nullable=False)
    password_hash = Column(String, nullable=False)


class Wallet(Base):
    __tablename__ = "wallet_balances"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    currency = Column(String(3), nullable=False)
    balance = Column(Numeric(18, 4), default=0, nullable=False)

    __table_args__ = (
        UniqueConstraint("user_id", "currency"),
    )


class Transaction(Base):
    __tablename__ = "transactions"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    operation_id = Column(String, unique=True, nullable=False)
    type = Column(String, nullable=False)
    currency = Column(String(3), nullable=False)
    amount = Column(Numeric(18, 4), nullable=False)
    rate = Column(Numeric(18, 6), nullable=True)
    created_at = Column(DateTime, server_default=func.now())
