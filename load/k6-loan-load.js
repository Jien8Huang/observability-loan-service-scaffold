// k6 load test — drives the loan lifecycle (POST → GET → DELETE) at a steady RPS.
// Calibrated to ~10 RPS sustained, ~50 RPS peak, well under Datadog free-trial
// span ingestion limits while still producing visible RED metrics.
//
// Run as a Kubernetes Job from inside the cluster (see load/k6-job.yaml). LIVE_URL
// env is the in-cluster Service DNS so we don't pay ALB cost for load. For a
// real-traffic-feel experiment, change LIVE_URL to the public live URL.

import http from 'k6/http';
import { check, sleep, group } from 'k6';
import { Counter, Trend } from 'k6/metrics';

const BASE = __ENV.LIVE_URL || 'http://youlend-loan-api.default.svc.cluster.local:8080';

const errorCount = new Counter('loan_lifecycle_errors');
const lifecycleDuration = new Trend('loan_lifecycle_ms', true);

export const options = {
  scenarios: {
    steady: {
      executor: 'constant-arrival-rate',
      rate: 10,
      timeUnit: '1s',
      duration: '8m',
      preAllocatedVUs: 20,
      maxVUs: 50,
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.05'], // global error budget for the run; chaos may push above this transiently
    http_req_duration: ['p(95)<500'],
  },
};

export default function () {
  group('loan_lifecycle', () => {
    const start = Date.now();
    const borrower = `loadtest-${Math.random().toString(36).slice(2, 8)}`;

    const create = http.post(
      `${BASE}/loans`,
      JSON.stringify({
        borrowerName: borrower,
        fundingAmount: 1000,
        repaymentAmount: 1100,
      }),
      { headers: { 'Content-Type': 'application/json' }, tags: { op: 'create' } }
    );

    const ok = check(create, {
      'POST /loans → 201': (r) => r.status === 201,
    });
    if (!ok) {
      errorCount.add(1);
      return;
    }

    const loanId = create.json('loanId');
    const get = http.get(`${BASE}/loans/${loanId}`, { tags: { op: 'get' } });
    check(get, { 'GET /loans/{id} → 200': (r) => r.status === 200 }) || errorCount.add(1);

    const del = http.del(`${BASE}/loans/${loanId}`, null, { tags: { op: 'delete' } });
    check(del, { 'DELETE /loans/{id} → 204': (r) => r.status === 204 }) || errorCount.add(1);

    lifecycleDuration.add(Date.now() - start);
  });

  sleep(0.1);
}

export function handleSummary(data) {
  return {
    stdout: JSON.stringify(data, null, 2),
  };
}
