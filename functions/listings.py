"""Public provider listings (Phase 6).

Customers must be able to browse approved providers, but `providers/{uid}`
holds private data (document paths, review fields) and `users/{uid}` holds
email and phone. So customers read `provider_listings/{uid}` instead: a
copy that contains ONLY what is safe to show, created for approved providers
and kept in sync by Cloud Functions. Clients can never write to it.
"""

from firebase_admin import firestore

LISTING_COLLECTION = "provider_listings"


def _strings(value):
    return [v for v in value if isinstance(v, str)] if isinstance(value, list) else []


def _number(value, default=0):
    return value if isinstance(value, (int, float)) and not isinstance(value, bool) else default


def build_listing(provider, user):
    """Return the public listing for a provider, or None if there should be none.

    A listing exists only while the provider is approved and the account is
    active. Anything else removes it from search.
    """
    if not provider or not user:
        return None
    if provider.get("verificationStatus") != "approved":
        return None
    if user.get("isActive") is False:
        return None

    image = user.get("profileImage")
    return {
        "providerId": provider.get("providerId"),
        "fullName": user.get("fullName") if isinstance(user.get("fullName"), str) else "",
        "profileImage": image if isinstance(image, str) and image else None,
        "description": provider.get("description")
        if isinstance(provider.get("description"), str) else "",
        "experienceYears": int(_number(provider.get("experienceYears"))),
        "skills": _strings(provider.get("skills")),
        "serviceAreas": _strings(provider.get("serviceAreas")),
        "categoryIds": _strings(provider.get("categoryIds")),
        "averageRating": float(_number(provider.get("averageRating"))),
        "reviewCount": int(_number(provider.get("reviewCount"))),
        "completedJobs": int(_number(provider.get("completedJobs"))),
        # Providers can pause new requests. Missing means available.
        "isAvailable": provider.get("isAvailable") is not False,
        "updatedAt": firestore.SERVER_TIMESTAMP,
    }


def sync_listing(db, uid):
    """Make `provider_listings/{uid}` match the current provider and user."""
    provider_snap = db.document(f"providers/{uid}").get()
    user_snap = db.document(f"users/{uid}").get()
    provider = provider_snap.to_dict() if provider_snap.exists else None
    user = user_snap.to_dict() if user_snap.exists else None
    if provider is not None:
        provider = {**provider, "providerId": uid}

    listing = build_listing(provider, user)
    ref = db.document(f"{LISTING_COLLECTION}/{uid}")
    if listing is None:
        ref.delete()
        return "removed"
    ref.set(listing)
    return "published"


def rebuild_all(db):
    """Re-create every listing. Used by the backfill script."""
    counts = {"published": 0, "removed": 0}
    for doc in db.collection("providers").stream():
        counts[sync_listing(db, doc.id)] += 1
    return counts
