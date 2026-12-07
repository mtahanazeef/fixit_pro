r"""Create the service categories in the Firestore EMULATOR.

Run from the `functions` folder (emulators must be running):
    venv\Scripts\python.exe scripts\seed_categories.py
Safe to run again: it overwrites the same documents.
"""

from _emulator import firestore, init

CATEGORIES = [
    ("plumbing", "Plumbing", "plumbing"),
    ("electrical", "Electrical", "electrical_services"),
    ("ac-repair", "AC Repair", "ac_unit"),
    ("appliance-repair", "Appliance Repair", "kitchen"),
    ("painting", "Painting", "format_paint"),
    ("carpentry", "Carpentry", "handyman"),
    ("cleaning", "Cleaning", "cleaning_services"),
]


def main():
    db = init()
    for order, (cid, name, icon) in enumerate(CATEGORIES):
        db.document(f"categories/{cid}").set(
            {
                "name": name,
                "icon": icon,
                "sortOrder": order,
                "isActive": True,
                "createdAt": firestore.SERVER_TIMESTAMP,
            }
        )
    print(f"Seeded {len(CATEGORIES)} categories.")


if __name__ == "__main__":
    main()
