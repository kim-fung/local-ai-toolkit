def search(query: str) -> str:
    notices = ["[A] Ferry at noon", "[B] Train at six"]
    term = query.strip()
    return next((line for line in notices if term and term in line), "No match")


if search("Ferry") != "[A] Ferry at noon" or search("Bus") != "No match" or search(" ") != "No match":
    raise RuntimeError("Search check failed")
print(search("Ferry"))
