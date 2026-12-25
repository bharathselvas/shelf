# How to add a Google Books key (optional)

**You don't need this to use Shelf.** Search works straight away using
[Open Library](https://openlibrary.org), a free public book database.

Add a key only if you want Shelf to search Google Books instead, for example when
Open Library doesn't have your book. It's free and takes about five minutes. It's
easier on a computer, but a phone works too.

## What is a key?

It's a long code that tells Google who is asking for book details. Shelf doesn't
come with one, so your searches use your own.

## Get your key

1. **Sign in.** Open [Google Cloud Console](https://console.cloud.google.com/) and
   sign in with any Google account. Accept the terms if asked. You don't need the
   free trial or a payment card for this.
2. **Create a project.** Click the project menu at the top, then **New project**.
   Name it `Shelf` and click **Create**. Make sure it's selected afterwards.
3. **Turn on book search.** Open the
   [Books API page](https://console.cloud.google.com/apis/library/books.googleapis.com)
   and click **Enable**.
4. **Create the key.** Open
   [Credentials](https://console.cloud.google.com/apis/credentials), click
   **Create credentials**, then **API key**.
5. **Limit the key to books.** In the key's settings:
   - Under **API restrictions**, choose **Restrict key** and tick **Books API**.
   - Leave **Application restrictions** set to **None**. Any other choice makes
     Google refuse Shelf's searches.
   - Click **Save** or **Create**.
6. **Copy the key.** It usually starts with `AIza`.

Google changes these pages now and then, so a button may have a slightly different
name.

## Add it to Shelf

1. Open **Profile → Settings → Google Books API key**.
2. Paste the key.
3. Tap **Check**. You should see **Key works.**
4. Tap **Save**.

## If it doesn't work

| Shelf says | What to do |
| --- | --- |
| Key not valid | Copy the whole key again, with no spaces. |
| Google refused this key | Check that the Books API is enabled in the same project, and that **Application restrictions** is **None**. Then wait a few minutes. |
| This key's quota is used up | You've reached Google's daily limit. Try again tomorrow, or remove the key to use Open Library. |
| Couldn't reach Google | Check your internet connection. |

## Keep your key private

- Don't share it or post it in a screenshot. Others could use up your daily limit.
- Shelf keeps it on your phone and sends it only to Google. It isn't in your
  backups, so add it again on a new phone.
- **To stop using it:** clear the box in Shelf and tap **Save**. Search goes back to
  Open Library. You can also delete the key on Google's Credentials page.
