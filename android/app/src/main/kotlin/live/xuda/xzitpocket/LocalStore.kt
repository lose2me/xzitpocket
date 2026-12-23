package live.xuda.xzitpocket

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import java.io.ByteArrayOutputStream

/** One atomic transaction per revision. Chunks stay below CursorWindow limits. */
class LocalStore(context: Context) : SQLiteOpenHelper(context, "nexio.db", null, 1) {
    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            "CREATE TABLE snapshot(revision INTEGER, part INTEGER, data BLOB NOT NULL, PRIMARY KEY(revision, part))"
        )
    }

    override fun onUpgrade(db: SQLiteDatabase, from: Int, to: Int) = Unit

    fun load(previous: Boolean): String? {
        val out = ByteArrayOutputStream()
        readableDatabase
            .rawQuery(
                "SELECT data FROM snapshot WHERE revision=? ORDER BY part",
                arrayOf(if (previous) "1" else "0"),
            )
            .use { rows ->
                while (rows.moveToNext()) out.write(rows.getBlob(0))
            }
        return if (out.size() == 0) null else out.toString("UTF-8")
    }

    fun save(text: String) {
        val bytes = text.toByteArray(Charsets.UTF_8)
        require(bytes.isNotEmpty())
        val db = writableDatabase
        db.beginTransaction()
        try {
            db.delete("snapshot", "revision=1", null)
            db.execSQL("UPDATE snapshot SET revision=1 WHERE revision=0")
            val batch = 256 * 1024
            for (offset in bytes.indices step batch) {
                val record =
                    ContentValues().apply {
                        put("revision", 0)
                        put("part", offset / batch)
                        put("data", bytes.copyOfRange(offset, minOf(bytes.size, offset + batch)))
                    }
                db.insertOrThrow("snapshot", null, record)
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }
}
