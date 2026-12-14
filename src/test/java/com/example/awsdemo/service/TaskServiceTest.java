package com.example.awsdemo.service;

import com.example.awsdemo.dto.CreateTaskRequest;
import com.example.awsdemo.dto.TaskResponse;
import com.example.awsdemo.entity.Task;
import com.example.awsdemo.exception.TaskNotFoundException;
import com.example.awsdemo.repository.TaskRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class TaskServiceTest {

    @Mock
    private TaskRepository taskRepository;

    private TaskService taskService;

    @BeforeEach
    void setUp() {
        taskService = new TaskService(taskRepository);
    }

    @Test
    void createTask_validRequest_savesAndReturnsDto() {
        when(taskRepository.save(any(Task.class))).thenAnswer(invocation -> {
            Task t = invocation.getArgument(0);
            t.setId(1L);
            return t;
        });

        TaskResponse response = taskService.createTask(new CreateTaskRequest("  Deploy to EC2  ", "  Connect RDS MySQL  "));

        assertThat(response.id()).isEqualTo(1L);
        assertThat(response.title()).isEqualTo("Deploy to EC2");
        assertThat(response.description()).isEqualTo("Connect RDS MySQL");
        assertThat(response.completed()).isFalse();
    }

    @Test
    void getAllTasks_returnsOrderedDtos() {
        Task first = new Task("Task 1", "First");
        first.setId(1L);
        Task second = new Task("Task 2", "Second");
        second.setId(2L);

        when(taskRepository.findAllByOrderByCreatedAtDesc()).thenReturn(List.of(second, first));

        List<TaskResponse> tasks = taskService.getAllTasks();

        assertThat(tasks).hasSize(2);
        assertThat(tasks.get(0).title()).isEqualTo("Task 2");
        assertThat(tasks.get(1).title()).isEqualTo("Task 1");
    }

    @Test
    void markCompleted_existingTask_setsCompletedTrue() {
        Task task = new Task("Test RDS", "Verify table");
        task.setId(10L);
        when(taskRepository.findById(10L)).thenReturn(Optional.of(task));
        when(taskRepository.save(task)).thenReturn(task);

        TaskResponse response = taskService.markCompleted(10L);

        assertThat(response.completed()).isTrue();
        verify(taskRepository).save(task);
    }

    @Test
    void markCompleted_missingTask_throwsTaskNotFoundException() {
        when(taskRepository.findById(99L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> taskService.markCompleted(99L))
                .isInstanceOf(TaskNotFoundException.class)
                .hasMessageContaining("99");
    }

    @Test
    void deleteTask_missingTask_throwsTaskNotFoundException() {
        when(taskRepository.existsById(77L)).thenReturn(false);

        assertThatThrownBy(() -> taskService.deleteTask(77L))
                .isInstanceOf(TaskNotFoundException.class);
    }
}
