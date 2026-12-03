import time

import serial
import numpy as np

#PORT = "/dev/tty.usbmodem1422303"
PORT = "COM6"
Baudrate = 115200


N_IN = 784
N_OUT = 10

def synchronise_UART(serial_port):
    """
    Synchronizes the UART communication by sending a byte and waiting for a response.

    Args:
        serial_port (serial.Serial): The serial port object to use for communication.

    Returns:
        None
    """
    old_timeout = serial_port.timeout
    serial_port.timeout = 1.0                 # > 500 ms (délai de la carte), < 5 s
    serial_port.reset_input_buffer()
    while True:
        serial_port.write(b"\xAB")
        if serial_port.read(1) == b"\xCD":
            time.sleep(0.1)
            serial_port.reset_input_buffer()
            break
    serial_port.timeout = old_timeout         # on remet les 5 s pour les inférences


def send_inputs_to_FPGA(inputs, serial_port):
    """
    Sends a numpy array of inputs to the FPGA via a serial port.

    Args:
        inputs (numpy.ndarray): The inputs to send to the FPGA.
        serial_port (serial.Serial): The serial port to use for communication.

    Returns:
        None
    """
    inputs = inputs.astype(np.float32)
    buffer = b""
    for x in inputs:
        buffer += x.tobytes()
    serial_port.reset_input_buffer()
    serial_port.write(buffer)

def loopback_test(ser, n=20):
    bad = 0
    for i in range(n):
        x = np.asarray(X_test[i], dtype="<f4").ravel()
        ser.reset_input_buffer()
        ser.write(x.tobytes())
        back = np.frombuffer(ser.read(3136), dtype="<f4")
        ok = back.size == 784 and np.array_equal(back, x)
        if not ok:
            bad += 1
            print(f"image {i}: KO (reçu {back.size} floats)")
    print(f"{n - bad}/{n} images identiques")

def read_output_from_FPGA(serial_port):
    """
    Reads 40 + 4 bytes from the given serial port and returns a list of float values obtained by dividing each byte by 255.

    Args:
    serial_port: A serial port object.

    Returns:
    A list of float values obtained by dividing each byte by 255.
    """
    raw = serial_port.read(44)
    if(len(raw) != 44):
        raise TimeoutError(f"Received {len(raw)} bytes received from FPGA instead of 44 bytes")
    output = np.frombuffer(raw[:40], dtype="<f4").copy()
    tps_exec = int(np.frombuffer(raw[40:], dtype="<u4")[0])
    return output, tps_exec  # returns the output and the execution time in microseconds



def evaluate_model_on_FPGA(iterations, serial_port):
    """
    Evaluates the accuracy of a machine learning model on an FPGA device.

    Args:
        iterations (int): The number of iterations to run the evaluation for.
        serial_port (Serial): The serial port object used to communicate with the FPGA device.

    Returns:
        float: The accuracy of the model, as a percentage.
    """
    accuracy = 0
    excepted = []
    predicted = []
    confusion_matrix = np.zeros((N_OUT, N_OUT), dtype=int)

    for i in range(iterations):
        print(f"----- Iteration {i+1} -----")
        send_inputs_to_FPGA(X_test[i], serial_port)
        output, tps_exec = read_output_from_FPGA(serial_port)

        exp = int(np.argmax(Y_test[i]))
        pred = int(np.argmax(output))

        excepted.append(exp)
        predicted.append(pred)
        confusion_matrix[exp][pred] += 1

        accuracy = float(np.mean(np.array(excepted) == np.array(predicted)))

        print(f"   Expected output: {Y_test[i]}")
        print(f"   Received output: {output}")
        print(f"----------------------- Accuracy: {accuracy:.2f}\n")
        print(f"Execution time: {tps_exec} microseconds")
    return accuracy,excepted,predicted, confusion_matrix


if __name__ == '__main__':
    X_test = np.load("data/MNIST_xtest_NN_C2_16_10.npy")
    Y_test = np.load("data/MNIST_ytest_NN_C2_16_10.npy")

    with serial.Serial(PORT, 115200, timeout=5) as ser:
        print("Synchronising...")
        synchronise_UART(ser)
        print("Synchronised")

        print("Evaluating model on FPGA...")
        accuracy, excepted, predicted, confusion_matrix = evaluate_model_on_FPGA(100, ser)