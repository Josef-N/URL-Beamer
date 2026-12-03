// AppUtilities.h

#pragma once
#include <JuceHeader.h>

// Declare the global variable for access in other files
extern bool selectDirectoryToggleState;

// Declare the function to get the appropriate directory based on the platform
juce::File getAppGroupDirectory();

// --------------------------------------------------
// Standalone settings (stored in app sandbox on iOS)
juce::PropertiesFile& getStandaloneProperties();

// Startup alert
bool shouldSuppressStandaloneAlert();
void setSuppressStandaloneAlert (bool shouldSuppress);

// File chooser UX
bool  getStandaloneSelectDirectoryToggleState();
void  setStandaloneSelectDirectoryToggleState (bool state);

juce::String getStandaloneLastUsedFilePath();
void         setStandaloneLastUsedFilePath (const juce::String& path);

bool getStandaloneOpenLastUsedFileOnStartup();
void setStandaloneOpenLastUsedFileOnStartup (bool shouldOpen);

// Safe Mode Check on startup
bool getStandaloneAutoloadInProgress();
void setStandaloneAutoloadInProgress (bool inProgress);

// iOS native edit menu -----------------------------
void hideIOSMenuNative();
void showIOSMenuNative (juce::Component& component);

// Reopen a keyboard dismissed while its JUCE editor retained focus.
void observeIOSKeyboardDismissal();
bool reopenIOSKeyboardIfDismissed (juce::TextEditor& editor);

// --------------------------------------------------
// Decide whether a touch on an editor selects text or scrolls its viewport.
class TextEditorDragDirection : public juce::MouseListener
{
public:
    TextEditorDragDirection() = default;
    ~TextEditorDragDirection() override { reset(); }

    void mouseDown (const juce::MouseEvent& event) override
    {
        if (! event.source.isTouch() || activeEditor != nullptr)
            return;
        if (auto* editor = dynamic_cast<juce::TextEditor*> (event.eventComponent))
        {
            activeEditor = editor;
            sourceIndex = event.source.getIndex();
            directionDecided = false;
            editor->setViewportIgnoreDragFlag (true);
        }
    }
    void mouseDrag (const juce::MouseEvent& event) override
    {
        if (activeEditor == nullptr || directionDecided || event.source.getIndex() != sourceIndex)
            return;
        const auto offset = event.getOffsetFromDragStart();
        if (offset.getDistanceFromOrigin() < 4.0f)
            return;
        directionDecided = true;
        // Direction threshold: 1.0f = 45°; smaller values favour vertical scrolling.
        if (std::abs (offset.y) >= 0.6f * std::abs (offset.x))
            activeEditor->setViewportIgnoreDragFlag (false);
    }
    void mouseUp (const juce::MouseEvent& event) override
    {
        if (event.source.getIndex() == sourceIndex)
            reset();
    }
private:
    void reset()
    {
        if (activeEditor != nullptr)
            activeEditor->setViewportIgnoreDragFlag (false);
        activeEditor = nullptr;
        sourceIndex = -1;
        directionDecided = false;
    }
    juce::Component::SafePointer<juce::TextEditor> activeEditor;
    int sourceIndex = -1;
    bool directionDecided = false;
    JUCE_DECLARE_NON_COPYABLE_WITH_LEAK_DETECTOR (TextEditorDragDirection)
};
// --------------------------------------------------

// Auto scroll
int getIOSKeyboardOverlap (juce::Component& component, int clearance);

// Read fresh during layout. Unattached views have no resolved safe area yet.
struct IOSLayoutContext
{
    bool available = false;
    bool isIPad = false;
    juce::BorderSize<int> safeInsets;
};

IOSLayoutContext getIOSLayoutContext (juce::Component&);

struct ContentLayoutMetrics
{
    int topInset = 0;
    int topPadding = 8;
    int leftMargin = 8;
    int rightMargin = 8;
    int bottomInset = 0;
    bool compactWidePhonePortrait = false; // Geometry-based layout, not a device check.
};

ContentLayoutMetrics getContentLayoutMetrics (juce::Component&);

// Own alongside the editor; callbacks are coalesced on the message thread.
class IOSLayoutObserver
{
public:
    IOSLayoutObserver (juce::Component&, std::function<void()>);
    ~IOSLayoutObserver();

private:
    struct Impl;
    std::unique_ptr<Impl> impl;
    JUCE_DECLARE_NON_COPYABLE_WITH_LEAK_DETECTOR (IOSLayoutObserver)
};
