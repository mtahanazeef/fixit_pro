r"""Approve or reject providers through the review_provider function.

Temporary dev tool until the admin dashboard exists (Phase 12). It signs in
as the admin and calls the real function, so the real checks apply.

    scripts\review_provider.py list
    scripts\review_provider.py approve <providerId> <admin-email>
    scripts\review_provider.py reject  <providerId> <admin-email> "reason text"
"""

import getpass
import json
import sys
import urllib.error
import urllib.request

from _emulator import PROJECT_ID, REGION, init

AUTH = "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1"
FUNCTIONS = f"http://127.0.0.1:5001/{PROJECT_ID}/{REGION}"


def post(url, body, token=None):
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    request = urllib.request.Request(
        url, json.dumps(body).encode(), headers, method="POST"
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        return json.load(error)


def list_submitted():
    db = init()
    docs = db.collection("providers").where("verificationStatus", "==", "submitted").stream()
    found = False
    for doc in docs:
        found = True
        data = doc.to_dict()
        print(f"{doc.id}  skills={data.get('skills')}  areas={data.get('serviceAreas')}")
        print(f"    {data.get('description')}")
    if not found:
        print("No providers are waiting for review.")


def review(decision, provider_id, email, reason):
    password = getpass.getpass("Admin password: ")
    login = post(f"{AUTH}/accounts:signInWithPassword?key=fake-key",
                 {"email": email, "password": password, "returnSecureToken": True})
    if "idToken" not in login:
        sys.exit(f"Sign-in failed: {login}")
    data = {"providerId": provider_id, "decision": decision}
    if reason:
        data["reason"] = reason
    result = post(f"{FUNCTIONS}/review_provider", {"data": data}, login["idToken"])
    print(json.dumps(result, indent=2))


def main():
    args = sys.argv[1:]
    if args == ["list"]:
        list_submitted()
    elif len(args) >= 3 and args[0] in ("approve", "reject"):
        review(args[0], args[1], args[2], args[3] if len(args) > 3 else None)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
