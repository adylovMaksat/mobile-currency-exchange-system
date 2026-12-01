
import httpx
from fastapi import HTTPException

NBP_API_URL = (
    "https://api.nbp.pl/api/exchangerates/tables/A/"
    "?format=json"
)

SUPPORTED_CURRENCIES = ["USD", "EUR", "GBP", "CHF"]


def get_exchange_rates():
    try:
        response = httpx.get(NBP_API_URL, timeout=10.0)
        response.raise_for_status()

        data = response.json()[0]

        rates = [
            {
                "currency": item["code"],
                "rate": item["mid"]
            }
            for item in data["rates"]
            if item["code"] in SUPPORTED_CURRENCIES
        ]

        return {
            "source": "NBP",
            "base_currency": "PLN",
            "effective_date": data["effectiveDate"],
            "rates": rates
        }

    except (httpx.HTTPError, ValueError, KeyError, IndexError):
        raise HTTPException(
            status_code=503,
            detail="Exchange rate service unavailable"
        )
