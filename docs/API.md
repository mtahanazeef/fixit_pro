# FixIt Pro - Backend API

The app talks to **20 callable Cloud Functions** (Python, 2nd gen, region `asia-south1`). Each is an HTTPS
endpoint that the Firebase SDK calls with a JSON body (`data`) and that answers with JSON. The caller's
sign-in token and role (custom claim) travel with every call; the function checks them itself.

Errors use Firebase codes: `unauthenticated`, `permission-denied`, `invalid-argument`, `failed-precondition`,
`not-found`, `resource-exhausted` (rate limit or daily AI limit).

Flutter example:
```dart
final result = await FirebaseBootstrap.functions
    .httpsCallable('create_booking')
    .call({'providerId': id, 'categoryId': 'plumbing', ...});
```

| Function | Who | Request fields | What it does |
|---|---|---|---|
| `register_account` | anyone | account fields (name, email, password, phone, role customer/provider) | Creates the Auth user, sets the role claim and the profile documents. Roll back on failure. |
| `submit_verification` | provider | (uses uploaded document paths) | Sends the provider's documents for review. Rate limited. |
| `review_provider` | admin | `providerId`, `decision`, `reason` | Approves or rejects a provider; writes an audit log. |
| `create_booking` | customer | `providerId`, `categoryId`, description/address fields, `preferredDate`, `preferredTime`, `imageCount` | Creates a booking in status `requested`. Rate limited. |
| `cancel_booking` | customer | `bookingId`, `reason` | Cancels while the status allows it. |
| `respond_to_booking` | provider | `bookingId`, `decision` (accept/reject) | Accepts or rejects a request. |
| `start_job` | provider | `bookingId` | Moves a confirmed booking to in progress. |
| `complete_job` | provider | `bookingId` | Marks the job completed. |
| `submit_quotation` | provider | `bookingId`, `estimatedPrice`, `description` | Sends a price quotation. Rate limited. |
| `respond_to_quotation` | customer | `quotationId`, `decision` | Accepts or rejects the quotation. |
| `send_message` | booking participants | `bookingId`, `text` | Adds a chat message. Rate limited. |
| `mark_chat_read` | booking participants | `bookingId` | Clears the caller's unread count. |
| `register_device_token` | signed in | `token`, `platform` | Stores a push token. Rate limited. |
| `unregister_device_token` | signed in | `token` | Removes a push token (sign-out). |
| `set_user_active` | admin | `uid`, `isActive` | Suspends or restores an account. |
| `save_category` | admin | `categoryId`, `name`, `sortOrder`, `isActive`, `isNew` | Creates or edits a service category. |
| `ask_assistant` | customer | `message`, `history` | FixIt AI: suggests a category and next steps. 30 per day. |
| `submit_review` | customer | `bookingId`, `rating`, `comment` | Rates a completed job (once). Rate limited. |
| `file_complaint` | customer / provider | `bookingId`, `reason`, `description` | Reports a problem on a booking. Rate limited. |
| `resolve_complaint` | admin | `complaintId`, `status`, `resolution` | Closes a complaint with a note. |

Field names above were taken from the function code; the exact optional fields and limits are in each module's
validation (`functions/validation.py`) and tests. Where a table cell is general ("account fields"), read the
matching `*_logic` function.

## Triggers (not called by the app)
| Trigger | Fires on | Does |
|---|---|---|
| `sync_listing_from_provider` | provider document changes | Keeps the public `provider_listings` copy up to date. |
| `sync_listing_from_user` | user document changes | Keeps name and active state in the listing. |
| `notify_booking_change` | booking changes | Writes in-app notification and sends push. |
| `notify_new_message` | new chat message | Notifies the other participant. |

## External API
`ask_assistant` calls the **Gemini REST API** from the server (key in `GEMINI_API_KEY`, 15-second limit,
reply validated against active categories). If the call fails or no key is set, the built-in `BasicHelper`
answers. The exact Gemini request format and model name were never run against the live API in my tests;
check `source: "ai"` in a real reply after setting a key.
