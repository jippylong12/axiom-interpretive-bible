package org.aibproject.android

import android.content.pm.PackageManager
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class AIBInstrumentedSmokeTest {

    @get:Rule
    val composeRule = createAndroidComposeRule<MainActivity>()

    @Test
    fun mainActivityRendersOfflineFourTabShellAndNavigatesAcrossTabs() {
        val packageInfo = composeRule.activity.packageManager.getPackageInfo(
            composeRule.activity.packageName,
            PackageManager.GET_PERMISSIONS,
        )
        val permissions = packageInfo.requestedPermissions?.toList().orEmpty()
        assertFalse(permissions.contains("android.permission.INTERNET"))

        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithTag("reader_top_bar").assertExists()
            }.isSuccess
        }

        val rootBounds = composeRule.onNodeWithTag("aib_root_scaffold").getUnclippedBoundsInRoot()
        listOf("nav_tab_read", "nav_tab_search", "nav_tab_saved", "nav_tab_plans").forEach { tag ->
            val node = composeRule.onNodeWithTag(tag)
            node.assertIsDisplayed()
                .assertWidthIsAtLeast(48.dp)
                .assertHeightIsAtLeast(48.dp)
            assertTrue(node.getUnclippedBoundsInRoot().right <= rootBounds.right + 1.dp)
        }

        composeRule.onNodeWithTag("nav_tab_search").performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithContentDescription("Search Scripture input")
            .performTextInput("\"silver cord\"")
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithText("Ecclesiastes 12:6").assertIsDisplayed()
            }.isSuccess
        }

        composeRule.onNodeWithTag("nav_tab_saved").performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithText("Saved Library").assertIsDisplayed()

        composeRule.onNodeWithTag("nav_tab_plans").performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithText("Reading Plans").assertIsDisplayed()

        composeRule.onNodeWithTag("nav_tab_read").performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("reader_top_bar").assertIsDisplayed()
    }
}
