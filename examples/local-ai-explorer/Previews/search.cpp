#include <iostream>
#include <string_view>

std::string_view search(std::string_view term) {
    constexpr std::string_view notices[] = {"[A] Ferry at noon", "[B] Train at six"};
    constexpr auto spaces = " \t\r\n";
    auto start = term.find_first_not_of(spaces);
    if (start == term.npos) return "No match";
    term = term.substr(start, term.find_last_not_of(spaces) - start + 1);
    for (auto line : notices) if (line.find(term) != line.npos) return line;
    return "No match";
}

int main() {
    if (search("Ferry") != "[A] Ferry at noon" || search("Bus") != "No match" || search(" ") != "No match") return 1;
    std::cout << search("Ferry") << '\n';
}
