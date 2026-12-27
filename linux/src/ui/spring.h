#pragma once
#include <algorithm>
#include <cmath>

// A spring without bounce. Its place and speed are known at any moment, so a
// move that is interrupted halfway carries on at the same speed.
struct Spring {
    double from = 0, speed = 0, to = 0, start = 0, rate = 20;
    Spring(double value = 0) : from(value), to(value) {}
    struct State { double value, speed; };
    State at(double time) const {
        const double t = std::max(0.0, time - start), a = from - to, b = speed + rate * a, fall = std::exp(-rate * t);
        return {to + (a + b * t) * fall, (b - rate * (a + b * t)) * fall};
    }
    void go(double goal, double pace, double time, double delay = 0) {
        // Waiting words keep still first. Moving ones never wait.
        const State now = at(time);
        const bool still = std::abs(now.speed) < 0.001;
        from = now.value; speed = still ? 0 : now.speed; to = goal; rate = pace;
        start = time + (still ? delay : 0);
    }
    double ends(double size) const {
        const double gap = std::max(std::abs(from - to), std::abs(speed) / rate);
        return gap < size ? start : start + (std::log(gap / size) + 2.4) / rate;
    }
};
