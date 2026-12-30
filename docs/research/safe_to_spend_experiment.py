"""Preliminary comparison of three safe-to-spend methods on made-up budgets.

Each method answers one question every day: how much can be spent today?
It only sees what a person would know that day. The simulated person wants to
spend a random amount each day, and spends the smaller of that and the limit.
"""
import json, math, random, statistics as st
DAYS, SEEDS = 364, 40          # 52 weeks, 40 made-up people for each pattern
WARM = 56                      # the first 8 weeks only build history
PATTERNS = ["Steady pay", "Shift work", "Delivery work", "Monthly benefit", "Mixed income"]

def person(pattern, seed):
    r = random.Random(f"{pattern}-{seed}")
    monthly = r.uniform(2200, 4200); pay = [0.0] * DAYS; bills = [0.0] * DAYS
    for d in range(DAYS):
        if pattern == "Steady pay" and d % 14 == 4: pay[d] = monthly * 12 / 26
        if pattern in ("Shift work", "Mixed income") and d % 14 == 4:
            share = 1 if pattern == "Shift work" else 0.55
            pay[d] += max(0, r.gauss(1, .30)) * monthly * 12 / 26 * share
        if pattern in ("Delivery work", "Mixed income") and d % 7 == 1:
            share = 1 if pattern == "Delivery work" else 0.45
            pay[d] += (0 if r.random() < .10 else max(0, r.gauss(1.11, .45))) * monthly * 12 / 52 * share
        if pattern == "Monthly benefit" and d % 30 == 28: pay[d] = monthly
    rent = monthly * r.uniform(.34, .46); others = [(r.randrange(30), monthly * r.uniform(.02, .06)) for _ in range(4)]
    for d in range(DAYS):
        if d % 30 == 29: bills[d] += rent
        for day, amount in others:
            if d % 30 == day: bills[d] += amount
    base = max(8, (monthly - rent - sum(a for _, a in others)) / 30)
    want = [max(0, r.gauss(1, .5)) * base * (1.6 if d % 7 in (4, 5) else .9) for d in range(DAYS)]
    return monthly, pay, bills, want

def next_pay(pay, d): return next((k for k in range(d + 1, min(d + 32, DAYS)) if pay[k] > 0 ), min(d + 14, DAYS))

def scheduled(pattern, d):
    """Paydays are known ahead of time, amounts are not."""
    for k in range(d + 1, d + 40):
        if pattern in ("Steady pay", "Shift work") and k % 14 == 4: return k
        if pattern == "Delivery work" and k % 7 == 1: return k
        if pattern == "Mixed income" and (k % 14 == 4 or k % 7 == 1): return k
        if pattern == "Monthly benefit" and k % 30 == 28: return k

def run(method, pattern, seed):
    monthly, pay, bills, want = person(pattern, seed)
    budget = monthly - sum(bills[:30]); cash = monthly * .35; month_spent = 0
    short = useful = wanted = 0; low_run = False; unused = []; events = 0
    for d in range(DAYS):
        if d % 30 == 0: month_spent = 0
        cash += pay[d] - bills[d]
        dom = d % 30
        if method == "Daily average":
            limit = max(0, budget - month_spent) / (30 - dom)
        else:
            k = scheduled(pattern, d); due = sum(bills[d + 1:min(k + 1, DAYS)])
            if method == "Payday-aware":
                limit = max(0, cash - due) / (k - d)
            else:
                # Look 30 days ahead with a cautious pay estimate: the 25th percentile of recent pays.
                past = [p for p in pay[max(0, d - 84):d + 1] if p > 0]
                guess = sorted(past)[max(0, int(len(past) * .25) - (1 if len(past) % 4 == 0 else 0))] if past else 0
                limit = max(0, cash - due) / (k - d); run_cash = cash; j = d
                days = 0; tightest = limit
                nexts = []; q = k
                while q is not None and q <= d + 30: nexts.append(q); q = scheduled(pattern, q)
                total = cash
                for e in range(d + 1, d + 31):
                    if e in nexts: total += guess
                    if e < DAYS: total -= bills[e]
                    tightest = min(tightest, max(0, total) / (e - d + (0 if e in nexts else 1)))
                limit = tightest
        spend = min(want[d], limit); cash -= spend; month_spent += spend
        if d >= WARM:
            wanted += want[d]; useful += spend
            if cash < -0.005:
                short += 1
                if not low_run: events += 1
                low_run = True
            else: low_run = False
            unused.append(max(0, cash))
    n = DAYS - WARM
    return dict(short=100 * short / n, events=events, met=100 * useful / wanted, unused=st.mean(unused) / monthly * 100)

METHODS = ["Daily average", "Payday-aware", "Forecast"]
out = {}
for m in METHODS:
    out[m] = {}
    for p in PATTERNS:
        rows = [run(m, p, s) for s in range(SEEDS)]
        out[m][p] = {k: st.mean(x[k] for x in rows) for k in rows[0]}
    out[m]["All"] = {k: st.mean(out[m][p][k] for p in PATTERNS) for k in ("short", "events", "met", "unused")}
if __name__ == "__main__":
    for m in METHODS:
        print(m); [print(f"  {p:16}", {k: round(v, 1) for k, v in out[m][p].items()}) for p in PATTERNS + ["All"]]
    json.dump(out, open("results.json", "w"), indent=1)
