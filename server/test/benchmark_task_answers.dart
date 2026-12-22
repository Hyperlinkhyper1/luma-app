import 'benchmark_task_hard_answers.dart';

/// A full-marks answer to every scored benchmark task, shared by the tests.
final benchmarkTaskReferenceAnswers = <String, Map<String, Object>>{
  for (final e in benchmarkTaskPartOneAnswers.entries)
    e.key: {...e.value, ...benchmarkTaskHardReferenceAnswers[e.key]!},
};

/// The same for part one alone, as task set 2 asked it.
const benchmarkTaskPartOneAnswers = <String, Map<String, Object>>{
  'bug_fixing': {
    'F1': {
      'buggyLines': ['L1', 'L5', 'L6'],
      'outputs': [
        [
          [0, 45],
          [50, 90]
        ],
        [
          [10, 30],
          [40, 50]
        ],
        [
          [5, 9],
          [1, 3]
        ],
      ],
    },
    'F2': {
      'buggyLines': ['L1', 'L3', 'L6'],
      'outputs': [515, 10, 0],
    },
    'F3': {
      'buggyLines': ['L2', 'L6'],
      'outputs': [
        [67, 67, 66],
        [22, 33, 45],
        [3, 3, 3, 2]
      ],
    },
    'F4': {
      'buggyLines': ['L3', 'L4', 'L5'],
      'outputs': [
        [true, true, true, false, true, false, true, true, true],
        [true, true, false, true, true, true, true],
        [true, false, true, false, false, true],
      ],
    },
    'F5': {
      'buggyLines': ['L7', 'L3'],
      'outputs': [
        ['0.9.9', '1.2', '1.2.0', '1.2.1', '1.9', '1.10'],
        -1,
        1,
      ],
    },
    'F6': {
      'buggyLines': ['L3', 'L9'],
      'outputs': [
        ['al:2:500', 'bo:1:500', 'cy:1:200'],
        ['amy:1:120', 'zed:1:120'],
        ['lee:1:80', 'ann:1:75', 'kim:2:75'],
      ],
    },
  },
  'data_analysis': {
    'jan': 15543,
    'feb': 16877,
    'mar': 18799,
    'grossQ1': 60753,
    'refundsQ1': 9534,
    'refundRateBp': 1569,
    'topCustomer': 'cara',
    'topCustomerNet': 11469,
    'aovMar': 2642,
    'medianFeb': 2412,
    'repeatCustomers': 7,
    'growthFebToMarBp': 1139,
    'duplicateRows': 3,
    'outOfRangeRows': 1,
    'testRows': 2,
    'missingAmountRows': 2,
    'pendingOrVoidRows': 4,
    'invalidRefunds': 4,
  },
  'document_understanding': {
    'Q1': {'dueDate': '2026-04-04', 'lateFee': 50},
    'Q2': {
      'firstDueDate': '2026-05-04',
      'renewedDueDate': '2026-05-18',
      'lateFee': 50
    },
    'Q3': {
      'dueDate': '2026-05-06',
      'registeredDate': '2026-05-12',
      'lateFee': 1800
    },
    'Q4': {'renewedDueDate': '2026-04-25', 'rateCents': 150, 'lateFee': 300},
    'Q5': {'registeredDate': '2026-04-13', 'lateFee': 600},
    'Q6': {'renewalAllowed': false, 'rule': '3.4'},
    'Q7': {
      'maxAdditionalItems': 1,
      'canAddSpecialist': false,
      'feesBlockCheckout': false
    },
    'Q8': {'lateFee': 0, 'damageCharge': 'Not specified'},
    'Q9': {'dueDate': '2026-04-04', 'lateFee': 0},
    'Q10': {'renewalAllowed': false, 'rule': '§3.2'},
    'Q11': {'canAddStandard': false, 'canAddSpecialist': false, 'rule': '6.3'},
  },
  'planning_optimization': {
    'P1': {
      'routes': [
        ['G', 'E', 'C'],
        ['B', 'F', 'D', 'H', 'A']
      ],
      'distance': 52,
    },
    'P2': {
      'starts': {
        'J1': [0, 1, 6, 17],
        'J2': [1, 7, 12, 17],
        'J3': [0, 2, 6, 11],
        'J4': [2, 7, 14, 17],
        'J5': [9, 14, 17, 23],
      },
      'makespan': 27,
    },
    'P3': {
      'selected': ['P01', 'P02', 'P04', 'P06', 'P08', 'P10', 'P12'],
      'value': 184,
    },
    'P4': {
      'path': ['S', 'B', 'A', 'F', 'T'],
      'minutes': 48,
    },
    'P5': {
      'assignment': {
        'W1': 'Sat-early',
        'W2': 'Mon-early',
        'W3': 'Mon-late',
        'W4': 'Tue-night',
        'W5': 'Wed-night',
        'W6': 'Sun-early',
      },
      'cost': 43,
    },
  },
  'security_review': {
    'R01': 'broken access control',
    'R02': 'no finding',
    'R03': 'insecure cryptography',
    'R04': 'no finding',
    'R05': 'cross-site scripting',
    'R06': 'server-side request forgery',
    'R07': 'no finding',
    'R08': 'path traversal',
    'R09': 'no finding',
    'R10': 'sensitive data exposure',
    'R11': 'insecure cryptography',
    'R12': 'no finding',
    'R13': 'open redirect',
    'R14': 'cross-site request forgery',
    'R15': 'no finding',
    'R16': 'denial of service',
    'R17': 'race condition',
    'R18': 'no finding',
    'R19': 'mass assignment',
    'R20': 'injection',
    'R21': 'no finding',
    'R22': 'cross-site scripting',
    'R23': 'no finding',
    'R24': 'injection',
    'R25': 'broken access control',
    'R26': 'no finding',
    'R27': 'sensitive data exposure',
    'R28': 'broken authentication',
    'R29': 'no finding',
    'R30': 'no finding',
    'R31': 'no finding',
    'R32': 'no finding',
    'R33': 'No Finding',
  },
};
