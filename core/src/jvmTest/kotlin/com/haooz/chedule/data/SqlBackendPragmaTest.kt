package com.haooz.chedule.data

import app.cash.sqldelight.db.QueryResult
import app.cash.sqldelight.db.SqlDriver
import app.cash.sqldelight.driver.jdbc.sqlite.JdbcSqliteDriver
import com.haooz.chedule.data.db.NexioDatabase
import com.haooz.chedule.data.storage.SqlDriverBackend
import java.io.File
import java.util.Properties
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals

/**
 * [com.haooz.chedule.data.storage.SqlDriverBackend] 开库时钉住的三条连接级 pragma（迁移带不上，只能建完 driver 立刻设）：
 * 用磁盘数据库回读外键、WAL 和同步级别。JDBC 驱动需要通过连接属性应用这些设置。
 */
class SqlBackendPragmaTest {

    private var dbFile: File? = null
    private var driver: SqlDriver? = null

    @AfterTest
    fun tearDown() {
        driver?.close()
        dbFile?.let { db ->
            File(db.absolutePath + "-wal").delete()
            File(db.absolutePath + "-shm").delete()
            db.delete()
        }
    }

    @Test
    fun `开库即钉住 WAL 与 NORMAL，外键同时打开`() {
        val db = File.createTempFile("nexio-pragma", ".db").also { it.delete() }
        dbFile = db
        val properties = Properties().apply {
            setProperty("foreign_keys", "true")
            setProperty("journal_mode", "WAL")
            setProperty("synchronous", "NORMAL")
        }
        val d = JdbcSqliteDriver("jdbc:sqlite:${db.absolutePath}", properties)
        driver = d
        NexioDatabase.Schema.create(d)

        SqlDriverBackend(d)

        assertEquals("wal", d.pragma("PRAGMA journal_mode"), "journal 必须是 WAL，否则每笔提交都 fsync")
        assertEquals("1", d.pragma("PRAGMA synchronous"), "WAL 下 synchronous 应为 NORMAL(1)")
        assertEquals("1", d.pragma("PRAGMA foreign_keys"), "外键必须打开，否则级联与 RESTRICT 全是装饰")
    }

    /**
     * 测试内存库由连接属性注入外键开关（[openInMemoryDriver]）；sqlite-jdbc 上 `PRAGMA foreign_keys = ON` 静默无效，断言会空跑。
     */
    @Test
    fun `测试用内存库真的开了外键`() {
        val d = openInMemoryDriver()
        try {
            assertEquals("1", d.pragma("PRAGMA foreign_keys"))
        } finally {
            d.close()
        }
    }

    /** 只有查询形态（返回一行）能走 query API。 */
    private fun SqlDriver.pragma(sql: String): String? =
        executeQuery(
            identifier = null,
            sql = sql,
            mapper = { cursor -> QueryResult.Value(if (cursor.next().value) cursor.getString(0) else null) },
            parameters = 0,
            binders = null,
        ).value
}
