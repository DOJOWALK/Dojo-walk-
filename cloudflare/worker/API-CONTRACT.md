# DOJO WALK Sync API contract

Base URL: the deployed Worker URL (not created yet).

## Request

`POST /v1/sync`

Headers:
- `Authorization: Bearer <API_TOKEN>`
- `Content-Type: application/json`

Body:
```json
{
  "customers": [
    { "id": "customer-id", "name": "Customer", "petName": "Pet" }
  ],
  "walks": [
    {
      "id": "walk-id",
      "customerId": "customer-id",
      "scheduledAt": "2026-12-01T07:00:00.000",
      "startedAt": "2026-12-01T07:02:00.000",
      "finishedAt": "2026-12-01T07:32:00.000",
      "durationSeconds": 1800,
      "distanceMeters": 1200,
      "route": [
        { "lat": 28.60, "lon": 77.40, "accuracy": 8.0 }
      ]
    }
  ],
  "payments": [],
  "expenses": []
}
```

The `route` array is stored in the normalized `route_points` table, not duplicated in the walk JSON payload. The other walk fields remain in `walks.payload`.

## Success

The API returns `ok: true`, accepted record counts, and `syncedAt`. The client must compare accepted counts to the submitted counts before marking its local records as synced.

## Important limitations before production
- This API is not deployed yet.
- The current bearer token is suitable only for protected server-to-server testing. A token embedded in an Android APK is extractable and must never be used as the app's permanent authentication method.
- Implement a user/device login flow and short-lived access tokens before connecting the Android app.
- The current API only uploads/upserts. It does not download cloud records, resolve concurrent edits, or delete records.
- Never clear local app data just because a request was sent. Retain it until server acknowledgement and a tested restore path exist.
- No secrets belong in GitHub source files or chat messages.
