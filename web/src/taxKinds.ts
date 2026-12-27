const CAR = ['gas', 'maintenance', 'carInsurance', 'registration'], WORK = ['parking', 'phone', 'supplies', 'otherWork'], HEALTH = ['medicine', 'medical'];
export const TAX_KINDS = [...CAR, ...WORK, ...HEALTH, 'tuition', 'studentLoanInterest', 'donation'];
export const taxGroup = (kind: unknown) => { const k = String(kind); return CAR.includes(k) ? 'car' : WORK.includes(k) ? 'work' : HEALTH.includes(k) ? 'health' : 'other'; };
