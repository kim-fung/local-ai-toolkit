# 7. Correct a receipt before exporting JSON

Build a review workflow that works even when OCR is unavailable. Use only the generated receipt in [Receipt Review](../../examples/receipt-review/README.md).

**Checked — prints the installed OCR test plan only:**

```powershell
./winai qualify -Target ocr
```

1. **Exercise:** with build and window-launch approval, follow **Run offline** in the example using the required cached Windows Desktop inputs. Stop if the local restore can't resolve them. Start with the practice draft, not **Read with OCR**.
2. Compare each field to the image. Correct `19.9B` to `19.98`. Verify merchant, ISO date, currency and subtotal plus tax against total. Confirm, edit one field and check confirmation clears. Restore the correct value and confirm again.
3. With write approval, choose **Export JSON** and a new local filename. Inspect the result: `synthetic` must be true and `receipt` should contain only Merchant, Date, Currency, Subtotal, Tax and Total. Never overwrite a prior export. Use another name after a failed write.

**Example evidence:** the unpackaged check reported missing identity and unavailable scanning. The draft error was planted. Manual review and export are useful without OCR; they do not establish recognition accuracy. Keep native scanning open until a separately approved [installed target check](../target-qualification.md) succeeds.
