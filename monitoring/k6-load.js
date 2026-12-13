// k6 load test for the HPA demo (CPU target 50%, 2 -> 6 replicas).
//   k6 run -e BASE_URL=http://<EIP> monitoring/k6-load.js
// Watch in another terminal: kubectl -n dv-s23067305-2124 get hpa app -w
import http from 'k6/http';
import { check, sleep } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost';

export const options = {
  scenarios: {
    ramp: {
      executor: 'ramping-vus',
      startVUs: 0,
      stages: [
        { duration: '1m', target: 20 },
        { duration: '4m', target: 60 },
        { duration: '2m', target: 60 },
        { duration: '1m', target: 0 },
      ],
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.04'], // variant error budget: < 4 %
    http_req_duration: ['p(95)<300'], // variant latency SLO: p95 < 300 ms
  },
};

export default function () {
  const id = `k6-${__VU}-${__ITER}`;
  const params = { headers: { 'content-type': 'application/json', 'x-request-id': id } };

  const created = http.post(`${BASE_URL}/api/items`, JSON.stringify({ title: `challenge ${id}`, description: 'load test' }), params);
  check(created, { 'create 201': (r) => r.status === 201 });

  const list = http.get(`${BASE_URL}/api/items?limit=50`, params);
  check(list, { 'list 200': (r) => r.status === 200 });

  // CPU-heavier endpoint: password policy check (no DB access).
  const pw = http.post(`${BASE_URL}/api/admin/check-password`, JSON.stringify({ password: `Coding#Challenge-${id}` }), params);
  check(pw, { 'policy 200': (r) => r.status === 200 });

  sleep(0.2);
}
