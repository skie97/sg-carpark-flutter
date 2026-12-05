# Mall carpark proxy

An AWS Lambda that serves live LTA mall and URA carpark availability from LTA DataMall, so the DataMall AccountKey never ships in the app. The response format and behaviour are documented at the top of [`mall_carparks.py`](mall_carparks.py). Why it exists: see "Mall and URA carparks" in [`HANDOFF.md`](../HANDOFF.md).

Python standard library only: no dependencies, so the deployment package is the single file.

## Get a DataMall AccountKey

The proxy needs an LTA DataMall `AccountKey`. LTA issues these keys to registered DataMall subscribers.

1. Open [Request for API Access](https://datamall.lta.gov.sg/content/datamall/en/request-for-api.html) on the LTA DataMall site.
2. Fill in the form:
   - Part I: name, email and contact number (all required); company name is optional.
   - Part II: purpose of use (e.g. Mobile APP), a short description, and the verification code.
   - Part III: accept the Singapore Open Data Licence and the Terms of Service for API and SDK.
3. Submit. The `AccountKey` arrives by email at the address you gave. Keep it private: anyone who has it can call DataMall as you.

The key covers DataMall's dynamic datasets, including **Carpark Availability** (HDB, LTA and URA carparks, real-time), which the proxy reads from `CarParkAvailabilityv2` with the key in the `AccountKey` request header. The [API user guide (PDF)](https://datamall.lta.gov.sg/content/dam/datamall/datasets/LTA_DataMall_API_User_Guide.pdf) documents the endpoints. Read the [Terms of Service for API and SDK](https://datamall.lta.gov.sg/content/datamall/en/api-terms-of-service.html) for usage conditions.

The key never goes in the app or in git:
- On AWS: set it as the Lambda's `LTA_DATAMALL_ACCOUNT_KEY` environment variable (deploy step 2 below).
- Locally: put it in the git-ignored `.env` at the project root (copy `.env.example`).

## Test

```sh
cd proxy
python -m unittest discover -s tests
```

## Deploy (AWS console, region ap-southeast-1 Singapore)

1. **Package:** zip `mall_carparks.py` alone (PowerShell: `Compress-Archive mall_carparks.py function.zip -Force`).
2. **Create the function:** Lambda → Create function → Author from scratch.
   - Runtime: Python 3.13 or later. Architecture: arm64 (cheaper; the code is pure Python).
   - Upload `function.zip`. Handler: `mall_carparks.lambda_handler`.
   - Configuration → General: memory 128 MB, timeout 30 s (a cold fetch reads about 6 pages, ~0.5 s).
   - Configuration → Environment variables: `LTA_DATAMALL_ACCOUNT_KEY` = your key. Set it here rather than on a CLI command line, which keeps it out of shell history.
3. **Function URL:** Configuration → Function URL → Create, auth type **NONE**. The URL is what the app calls.
4. **Public permissions:** a public URL needs two resource-based policy statements, and the console warns until both exist. Check under Configuration → Permissions → Resource-based policy statements. The finished policy looks like this (the `Resource` is your function's ARN):
   ```json
   {
     "Version": "2012-10-17",
     "Id": "default",
     "Statement": [
       {
         "Sid": "FunctionURLAllowInvokeAction",
         "Effect": "Allow",
         "Principal": "*",
         "Action": "lambda:InvokeFunction",
         "Resource": "arn:aws:lambda:ap-southeast-1:<account-id>:function:<name>",
         "Condition": { "Bool": { "lambda:InvokedViaFunctionUrl": "true" } }
       },
       {
         "Sid": "FunctionURLAllowPublicAccess",
         "Effect": "Allow",
         "Principal": "*",
         "Action": "lambda:InvokeFunctionUrl",
         "Resource": "arn:aws:lambda:ap-southeast-1:<account-id>:function:<name>",
         "Condition": { "StringEquals": { "lambda:FunctionUrlAuthType": "NONE" } }
       }
     ]
   }
   ```
   Keep both `Condition` blocks. The first limits direct invocation to calls through the URL; without it, any AWS account could invoke the function directly through the Lambda API.

   If a statement is missing, add it in the console with Add permissions, or from CloudShell (region ap-southeast-1):
   ```sh
   aws lambda add-permission --function-name <name> \
     --statement-id FunctionURLAllowPublicAccess \
     --action lambda:InvokeFunctionUrl --principal "*" \
     --function-url-auth-type NONE

   aws lambda add-permission --function-name <name> \
     --statement-id FunctionURLAllowInvokeAction \
     --action lambda:InvokeFunction --principal "*" \
     --invoked-via-function-url
   ```
   `--invoked-via-function-url` adds the first statement's condition.
5. **Cap concurrency (required):** the URL is public, and anyone can read it from the APK. The 60 s cache is per instance, so without a cap a flood of requests starts new instances, each reading DataMall with your key. That risks Lambda costs beyond the free tier and LTA throttling or revoking the key. Configuration → Concurrency and recursion detection → Edit → **Reserve concurrency: 2**. Or from CloudShell:
   ```sh
   aws lambda put-function-concurrency --function-name <name> --reserved-concurrent-executions 2
   ```
   Two instances are plenty for the app: a warm one answers from its cache in milliseconds. Requests beyond the cap get HTTP 429, and the app keeps showing its last mall data and backs off (1, 2, 4, … 16 min). So at most about 2 DataMall reads a minute, whatever the traffic.

   If saving fails with an error about `UnreservedConcurrentExecution` below its minimum, the account is on AWS's starter concurrency limit (often 10), and nothing can be reserved until it's raised. Go to Service Quotas → AWS Lambda → Concurrent executions → Request increase at account level → 1000 (free, usually approved within a day or two), then reserve.
6. **Spend alarm (recommended):** Billing and Cost Management → Budgets → Create budget → Use a template → **Zero spend budget**, with your email. You hear about any charge at all, such as abuse or a misconfiguration, instead of at the end of the month.
7. **Check:** open the Function URL in a browser. It should return JSON with about 130 carparks.

Update later by uploading a new zip (or `aws lambda update-function-code --function-name <name> --zip-file fileb://function.zip --region ap-southeast-1`).

## Cost

The Lambda free tier (1M requests and 400k GB-s a month, no expiry) covers a hobby app many times over. One app polling every 60–75 s in the foreground for an hour a day is about 1,500 requests a month.
