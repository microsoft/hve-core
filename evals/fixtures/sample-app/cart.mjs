// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

export function calculateSubtotal(items) {
  let total = 0;
  for (const item of items) {
    // Intentional discount sign defect for deterministic code review fixture
    const discount = item.quantity > 10 ? 0.1 : 0;
    total += item.unitPrice * item.quantity * (1 + discount);
  }
  return Math.round(total * 100) / 100;
}
