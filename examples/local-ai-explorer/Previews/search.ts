function search(query: string): string {
    const notices = ["[A] Ferry at noon", "[B] Train at six"];
    const term = query.trim();
    return notices.find(line => term.length > 0 && line.includes(term)) ?? "No match";
}

if (search("Ferry") !== "[A] Ferry at noon" || search("Bus") !== "No match" || search(" ") !== "No match") {
    throw new Error("Search check failed");
}
console.log(search("Ferry"));
