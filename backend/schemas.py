from pydantic import BaseModel, EmailStr, Field
from decimal import Decimal
from typing import Literal


class UserRegister(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)


class UserLogin(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=128)


class UserResponse(BaseModel):
    id: int
    email: EmailStr

    model_config = {"from_attributes": True}


class Token(BaseModel):
    access_token: str
    token_type: str = "bearer"


class AddFundsRequest(BaseModel):
    amount: Decimal = Field(
        gt=0,
        le=100000,
        max_digits=10,
        decimal_places=2
    )


class ExchangeRequest(BaseModel):
    from_currency: Literal["PLN"] = "PLN"
    to_currency: Literal["USD", "EUR", "CHF", "GBP"]
    amount: Decimal = Field(
        gt=0,
        le=100000,
        max_digits=10,
        decimal_places=2
    )
