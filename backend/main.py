
from fastapi import FastAPI, Depends, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from sqlalchemy.orm import Session
from sqlalchemy.exc import IntegrityError
from sqlalchemy import update
from decimal import Decimal, ROUND_HALF_UP
from uuid import uuid4

from database import Base, engine, get_db
import models
import schemas

from security import (
    hash_password,
    verify_password,
    create_access_token,
    decode_access_token
)

from rates import get_exchange_rates

Base.metadata.create_all(bind=engine)

app = FastAPI(
    title="Mobile Currency Exchange System",
    version="1.0.0"
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=[
        "http://localhost:8080",
        "http://127.0.0.1:8080"
    ],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"]
)

bearer_scheme = HTTPBearer(auto_error=False)


@app.get("/")
def home():
    return {
        "message": "Mobile Currency Exchange API",
        "status": "running",
        "milestone": "M2"
    }


@app.get("/health")
def health_check():
    return {"status": "healthy"}


@app.post(
    "/auth/register",
    response_model=schemas.UserResponse,
    status_code=201
)
def register(
    data: schemas.UserRegister,
    db: Session = Depends(get_db)
):
    email = data.email.lower()

    existing_user = db.query(models.User).filter(
        models.User.email == email
    ).first()

    if existing_user:
        raise HTTPException(
            status_code=409,
            detail="Email already registered"
        )

    user = models.User(
        email=email,
        password_hash=hash_password(data.password)
    )

    try:
        db.add(user)
        db.flush()

        wallet = models.Wallet(
            user_id=user.id,
            currency="PLN",
            balance=0
        )

        db.add(wallet)
        db.commit()
        db.refresh(user)

    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail="Registration conflict"
        )

    return user


@app.post("/auth/login", response_model=schemas.Token)
def login(
    data: schemas.UserLogin,
    db: Session = Depends(get_db)
):
    user = db.query(models.User).filter(
        models.User.email == data.email.lower()
    ).first()

    if not user or not verify_password(
        data.password, user.password_hash
    ):
        raise HTTPException(
            status_code=401,
            detail="Invalid email or password"
        )

    return {
        "access_token": create_access_token(user.id),
        "token_type": "bearer"
    }


def get_current_user(
    credentials: HTTPAuthorizationCredentials = Depends(bearer_scheme),
    db: Session = Depends(get_db)
):
    if credentials is None:
        raise HTTPException(
            status_code=401,
            detail="Authentication required"
        )

    user_id = decode_access_token(credentials.credentials)

    if user_id is None:
        raise HTTPException(
            status_code=401,
            detail="Invalid or expired token"
        )

    user = db.get(models.User, user_id)

    if user is None:
        raise HTTPException(
            status_code=401,
            detail="User not found"
        )

    return user


@app.get("/wallet")
def get_wallet(
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    wallets = db.query(models.Wallet).filter(
        models.Wallet.user_id == current_user.id
    ).all()

    return {
        "user_id": current_user.id,
        "balances": [
            {
                "currency": wallet.currency,
                "balance": str(wallet.balance)
            }
            for wallet in wallets
        ]
    }


@app.post("/wallet/add-funds")
def add_funds(
    data: schemas.AddFundsRequest,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    try:
        result = db.execute(
            update(models.Wallet)
            .where(
                models.Wallet.user_id == current_user.id,
                models.Wallet.currency == "PLN"
            )
            .values(
                balance=models.Wallet.balance + data.amount
            )
        )

        if result.rowcount != 1:
            db.rollback()
            raise HTTPException(
                status_code=404,
                detail="Wallet not found"
            )

        transaction = models.Transaction(
            user_id=current_user.id,
            operation_id=str(uuid4()),
            type="DEPOSIT",
            currency="PLN",
            amount=data.amount
        )

        db.add(transaction)

        wallet = db.query(models.Wallet).filter(
            models.Wallet.user_id == current_user.id,
            models.Wallet.currency == "PLN"
        ).one()

        db.commit()
        db.refresh(wallet)

        return {
            "message": "Funds added successfully",
            "currency": "PLN",
            "added_amount": str(data.amount),
            "balance": str(wallet.balance)
        }

    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail="Transaction conflict"
        )


@app.get("/rates")
def exchange_rates():
    return get_exchange_rates()


@app.post("/exchange")
def exchange_currency(
    data: schemas.ExchangeRequest,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    rates_data = get_exchange_rates()

    rate = next(
        (
            Decimal(str(item["rate"]))
            for item in rates_data["rates"]
            if item["currency"] == data.to_currency
        ),
        None
    )

    if rate is None or rate <= 0:
        raise HTTPException(
            status_code=400,
            detail="Exchange rate not available"
        )

    received_amount = (
        data.amount / rate
    ).quantize(
        Decimal("0.01"),
        rounding=ROUND_HALF_UP
    )

    if received_amount <= 0:
        raise HTTPException(
            status_code=400,
            detail="Exchange amount is too small"
        )

    try:
        result = db.execute(
            update(models.Wallet)
            .where(
                models.Wallet.user_id == current_user.id,
                models.Wallet.currency == "PLN",
                models.Wallet.balance >= data.amount
            )
            .values(
                balance=models.Wallet.balance - data.amount
            )
        )

        if result.rowcount != 1:
            db.rollback()
            raise HTTPException(
                status_code=400,
                detail="Insufficient PLN balance"
            )

        target_wallet = db.query(models.Wallet).filter(
            models.Wallet.user_id == current_user.id,
            models.Wallet.currency == data.to_currency
        ).first()

        if target_wallet is None:
            target_wallet = models.Wallet(
                user_id=current_user.id,
                currency=data.to_currency,
                balance=received_amount
            )
            db.add(target_wallet)

        else:
            db.execute(
                update(models.Wallet)
                .where(models.Wallet.id == target_wallet.id)
                .values(
                    balance=models.Wallet.balance + received_amount
                )
            )

        operation_id = str(uuid4())

        db.add(
            models.Transaction(
                user_id=current_user.id,
                operation_id=operation_id + "-OUT",
                type="EXCHANGE_OUT",
                currency="PLN",
                amount=data.amount,
                rate=rate
            )
        )

        db.add(
            models.Transaction(
                user_id=current_user.id,
                operation_id=operation_id + "-IN",
                type="EXCHANGE_IN",
                currency=data.to_currency,
                amount=received_amount,
                rate=rate
            )
        )

        db.commit()

        return {
            "message": "Currency exchanged successfully",
            "operation_id": operation_id,
            "from_currency": "PLN",
            "to_currency": data.to_currency,
            "sent_amount": str(data.amount),
            "received_amount": str(received_amount),
            "rate": str(rate),
            "source": "NBP",
            "effective_date": rates_data["effective_date"]
        }

    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail="Exchange transaction conflict"
        )

@app.get("/transactions")
def get_transactions(
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    transactions = db.query(models.Transaction).filter(
        models.Transaction.user_id == current_user.id
    ).order_by(
        models.Transaction.created_at.desc(),
        models.Transaction.id.desc()
    ).all()

    return {
        "user_id": current_user.id,
        "total": len(transactions),
        "transactions": [
            {
                "id": transaction.id,
                "operation_id": transaction.operation_id,
                "type": transaction.type,
                "currency": transaction.currency,
                "amount": str(transaction.amount),
                "rate": (
                    str(transaction.rate)
                    if transaction.rate is not None
                    else None
                ),
                "created_at": (
                    transaction.created_at.isoformat()
                    if transaction.created_at is not None
                    else None
                )
            }
            for transaction in transactions
        ]
    }